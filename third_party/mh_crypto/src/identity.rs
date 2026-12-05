//! Account signing key (ASK), device keys and ASK-signed device credentials (section 4.2).
//!
//! Credential wire format (v1), also the MLS BasicCredential identity (see README for why):
//!   version(1)=1 | userIdLen u16 BE | userId (UTF-8) | deviceSigPub(32) | deviceHpkePub(32)
//!   | createdAt i64 BE (ms) | signature(64)
//! signature = Ed25519(ASK, "mh-device-cred-v1" 0x00 | every preceding byte).

use crate::util::*;
use ed25519_dalek::{Signature, Signer, SigningKey, Verifier, VerifyingKey};
use hpke::prelude::*;
use hpke_rs_crypto::types::{AeadAlgorithm, KdfAlgorithm, KemAlgorithm};
use hpke_rs_rust_crypto::HpkeRustCrypto;

const CRED_DOMAIN: &[u8] = b"mh-device-cred-v1\0";

#[derive(Clone, Debug)]
pub struct KeyPair {
    pub secret: Vec<u8>,
    pub public: Vec<u8>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DeviceCredential {
    pub user_id: String,
    pub device_sig_pub: Vec<u8>,
    pub device_hpke_pub: Vec<u8>,
    pub created_at: i64,
}

/// A user's ASK public key the caller trusts (pinned / fetched and verified).
#[derive(Clone, Debug)]
pub struct PinnedAsk {
    pub user_id: String,
    pub ask_pub: Vec<u8>,
}

pub fn ask_generate() -> KeyPair {
    let sk = SigningKey::generate(&mut rand_core::OsRng);
    KeyPair { secret: sk.to_bytes().to_vec(), public: sk.verifying_key().to_bytes().to_vec() }
}

/// Import (and validate) an exported ASK secret; returns the key pair.
pub fn ask_import(secret: Vec<u8>) -> Res<KeyPair> {
    let s: [u8; 32] = secret.try_into().map_err(|_| "ask: secret must be 32 bytes".to_string())?;
    let sk = SigningKey::from_bytes(&s);
    Ok(KeyPair { secret: s.to_vec(), public: sk.verifying_key().to_bytes().to_vec() })
}

/// Export is the identity function on the 32-byte seed (kept for symmetry and to make
/// the wire format explicit: the exported form is the raw Ed25519 seed).
pub fn ask_export(pair: &KeyPair) -> Vec<u8> {
    pair.secret.clone()
}

pub fn device_sig_generate() -> KeyPair {
    ask_generate()
}

pub fn device_hpke_generate() -> Res<KeyPair> {
    let mut h = Hpke::<HpkeRustCrypto>::new(Mode::Base, KemAlgorithm::DhKem25519, KdfAlgorithm::HkdfSha256, AeadAlgorithm::Aes256Gcm);
    let kp = h.generate_key_pair().map_err(|e| format!("hpke keygen: {e:?}"))?;
    let (sk, pk) = kp.into_keys();
    Ok(KeyPair { secret: sk.as_slice().to_vec(), public: pk.as_slice().to_vec() })
}

fn cred_body(user_id: &str, sig_pub: &[u8], hpke_pub: &[u8], created_at: i64) -> Res<Vec<u8>> {
    if sig_pub.len() != 32 || hpke_pub.len() != 32 {
        return Err("credential: device keys must be 32 bytes".into());
    }
    let uid = user_id.as_bytes();
    if uid.is_empty() || uid.len() > u16::MAX as usize {
        return Err("credential: bad user id".into());
    }
    let mut b = vec![1u8];
    b.extend_from_slice(&(uid.len() as u16).to_be_bytes());
    b.extend_from_slice(uid);
    b.extend_from_slice(sig_pub);
    b.extend_from_slice(hpke_pub);
    b.extend_from_slice(&created_at.to_be_bytes());
    Ok(b)
}

pub fn sign_device_credential(ask_secret: Vec<u8>, user_id: String, device_sig_pub: Vec<u8>, device_hpke_pub: Vec<u8>, created_at: i64) -> Res<Vec<u8>> {
    let s: [u8; 32] = ask_secret.try_into().map_err(|_| "ask: secret must be 32 bytes".to_string())?;
    let sk = SigningKey::from_bytes(&s);
    let mut body = cred_body(&user_id, &device_sig_pub, &device_hpke_pub, created_at)?;
    let mut msg = CRED_DOMAIN.to_vec();
    msg.extend_from_slice(&body);
    body.extend_from_slice(&sk.sign(&msg).to_bytes());
    Ok(body)
}

/// Parse without verifying (to learn the user id before looking the ASK up).
pub fn parse_device_credential(credential: &[u8]) -> Res<DeviceCredential> {
    let err = || "credential: malformed".to_string();
    if credential.len() < 1 + 2 + 32 + 32 + 8 + 64 || credential[0] != 1 {
        return Err(err());
    }
    let n = u16::from_be_bytes([credential[1], credential[2]]) as usize;
    if credential.len() != 3 + n + 32 + 32 + 8 + 64 {
        return Err(err());
    }
    let user_id = String::from_utf8(credential[3..3 + n].to_vec()).map_err(|_| err())?;
    let mut o = 3 + n;
    let device_sig_pub = credential[o..o + 32].to_vec();
    o += 32;
    let device_hpke_pub = credential[o..o + 32].to_vec();
    o += 32;
    let created_at = i64::from_be_bytes(credential[o..o + 8].try_into().unwrap());
    Ok(DeviceCredential { user_id, device_sig_pub, device_hpke_pub, created_at })
}

pub fn verify_device_credential(ask_pub: Vec<u8>, credential: Vec<u8>) -> Res<DeviceCredential> {
    let parsed = parse_device_credential(&credential)?;
    let vk = VerifyingKey::from_bytes(&ask_pub.try_into().map_err(|_| "ask: public must be 32 bytes".to_string())?)
        .map_err(|_| "ask: invalid public key".to_string())?;
    let split = credential.len() - 64;
    let sig = Signature::from_slice(&credential[split..]).map_err(|_| "credential: bad signature bytes".to_string())?;
    let mut msg = CRED_DOMAIN.to_vec();
    msg.extend_from_slice(&credential[..split]);
    vk.verify(&msg, &sig).map_err(|_| "credential: signature does not chain to the user's ASK".to_string())?;
    Ok(parsed)
}

/// Verify a credential against a pinned-ASK list (looks the user up by the credential's own id).
pub fn verify_with_pins(pins: &[PinnedAsk], credential: &[u8]) -> Res<DeviceCredential> {
    let parsed = parse_device_credential(credential)?;
    let pin = pins
        .iter()
        .find(|p| p.user_id == parsed.user_id)
        .ok_or_else(|| format!("unknown ASK for user {}", parsed.user_id))?;
    verify_device_credential(pin.ask_pub.clone(), credential.to_vec())
}

/// Raw Ed25519 helpers for callers that need to sign/verify with a device key.
pub fn ed25519_sign(secret: &[u8], msg: &[u8]) -> Res<Vec<u8>> {
    let s: [u8; 32] = secret.try_into().map_err(|_| "ed25519: secret must be 32 bytes".to_string())?;
    Ok(SigningKey::from_bytes(&s).sign(msg).to_bytes().to_vec())
}

pub fn ed25519_verify(public: &[u8], msg: &[u8], sig: &[u8]) -> bool {
    let Ok(p) = <[u8; 32]>::try_from(public) else { return false };
    let Ok(vk) = VerifyingKey::from_bytes(&p) else { return false };
    let Ok(sg) = Signature::from_slice(sig) else { return false };
    vk.verify(msg, &sg).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ask_import_export() {
        let a = ask_generate();
        let b = ask_import(ask_export(&a)).unwrap();
        assert_eq!(a.public, b.public);
        assert!(ask_import(vec![1; 31]).is_err());
    }

    #[test]
    fn credential_roundtrip_and_rejections() {
        let ask = ask_generate();
        let other = ask_generate();
        let dev = device_sig_generate();
        let hp = device_hpke_generate().unwrap();
        let c = sign_device_credential(ask.secret.clone(), "user_1".into(), dev.public.clone(), hp.public.clone(), 1_700_000_000_000).unwrap();
        let p = verify_device_credential(ask.public.clone(), c.clone()).unwrap();
        assert_eq!(p.user_id, "user_1");
        assert_eq!(p.device_sig_pub, dev.public);
        assert_eq!(p.device_hpke_pub, hp.public);
        assert_eq!(p.created_at, 1_700_000_000_000);
        assert!(verify_device_credential(other.public.clone(), c.clone()).is_err(), "wrong ASK");
        let mut t = c.clone();
        t[5] ^= 1; // flip a byte of the user id
        assert!(verify_device_credential(ask.public.clone(), t).is_err());
        assert!(verify_device_credential(ask.public.clone(), c[..c.len() - 1].to_vec()).is_err());
        let pins = vec![PinnedAsk { user_id: "user_1".into(), ask_pub: ask.public.clone() }];
        assert!(verify_with_pins(&pins, &c).is_ok());
        assert!(verify_with_pins(&[], &c).unwrap_err().contains("unknown ASK"));
    }
}
