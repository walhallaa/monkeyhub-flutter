//! Sealed call signals (section 11): HPKE base mode (DHKEM X25519, HKDF-SHA256, AES-256-GCM)
//! to the target device's HPKE key, signed by the sender device key whose credential chains
//! to the sender's ASK. Plus a DTLS fingerprint extractor for SDP.
//!
//! Wire: version(1)=1 | enc(32) | HPKE ciphertext of
//!   credLen u16 BE | senderCredential | sig(64) | payload
//! sig = Ed25519(senderDeviceSigKey, "mh-signal-sig-v1" 0x00 | lp(aad) | targetHpkePub | lp(payload)).
//! HPKE info = "mh-signal-v1"; HPKE aad = caller aad (e.g. callId | fromDeviceId | toDeviceId | kind).

use crate::identity::*;
use crate::util::*;
use hpke::prelude::*;
use hpke_rs_crypto::types::{AeadAlgorithm, KdfAlgorithm, KemAlgorithm};
use hpke_rs_rust_crypto::HpkeRustCrypto;

const INFO: &[u8] = b"mh-signal-v1";

fn hpke() -> Hpke<HpkeRustCrypto> {
    Hpke::<HpkeRustCrypto>::new(Mode::Base, KemAlgorithm::DhKem25519, KdfAlgorithm::HkdfSha256, AeadAlgorithm::Aes256Gcm)
}

fn lp(x: &[u8]) -> Vec<u8> {
    let mut v = (x.len() as u32).to_be_bytes().to_vec();
    v.extend_from_slice(x);
    v
}

fn sig_msg(aad: &[u8], target_pub: &[u8], payload: &[u8]) -> Vec<u8> {
    let mut m = b"mh-signal-sig-v1\0".to_vec();
    m.extend_from_slice(&lp(aad));
    m.extend_from_slice(target_pub);
    m.extend_from_slice(&lp(payload));
    m
}

pub fn seal_signal(target_hpke_pub: Vec<u8>, sender_sig_secret: Vec<u8>, sender_credential: Vec<u8>, plaintext: Vec<u8>, aad: Vec<u8>) -> Res<Vec<u8>> {
    parse_device_credential(&sender_credential)?;
    let sig = ed25519_sign(&sender_sig_secret, &sig_msg(&aad, &target_hpke_pub, &plaintext))?;
    let mut inner = (sender_credential.len() as u16).to_be_bytes().to_vec();
    inner.extend_from_slice(&sender_credential);
    inner.extend_from_slice(&sig);
    inner.extend_from_slice(&plaintext);
    let (enc, ct) = hpke()
        .seal(&HpkePublicKey::new(target_hpke_pub), INFO, &aad, &inner, None, None, None)
        .map_err(|e| format!("signal seal: {e:?}"))?;
    let mut out = vec![1u8];
    out.extend_from_slice(&enc);
    out.extend_from_slice(&ct);
    Ok(out)
}

#[derive(Clone, Debug)]
pub struct OpenedSignal {
    pub sender_user_id: String,
    pub sender_device_sig_pub: Vec<u8>,
    pub sender_device_hpke_pub: Vec<u8>,
    pub payload: Vec<u8>,
}

/// Opens, verifies the credential against `pins` and the signature against the device key.
pub fn open_signal(my_hpke_secret: Vec<u8>, my_hpke_pub: Vec<u8>, sealed: Vec<u8>, aad: Vec<u8>, pins: Vec<PinnedAsk>) -> Res<OpenedSignal> {
    if sealed.len() < 1 + 32 + 16 || sealed[0] != 1 {
        return Err("signal: malformed".into());
    }
    let inner = hpke()
        .open(&sealed[1..33], &HpkePrivateKey::new(my_hpke_secret), INFO, &aad, &sealed[33..], None, None, None)
        .map_err(|_| "signal: decryption failed".to_string())?;
    if inner.len() < 2 {
        return Err("signal: malformed inner".into());
    }
    let cl = u16::from_be_bytes([inner[0], inner[1]]) as usize;
    if inner.len() < 2 + cl + 64 {
        return Err("signal: malformed inner".into());
    }
    let cred_bytes = &inner[2..2 + cl];
    let sig = &inner[2 + cl..2 + cl + 64];
    let payload = inner[2 + cl + 64..].to_vec();
    let cred = verify_with_pins(&pins, cred_bytes)?;
    if !ed25519_verify(&cred.device_sig_pub, &sig_msg(&aad, &my_hpke_pub, &payload), sig) {
        return Err("signal: bad sender signature".into());
    }
    Ok(OpenedSignal {
        sender_user_id: cred.user_id,
        sender_device_sig_pub: cred.device_sig_pub,
        sender_device_hpke_pub: cred.device_hpke_pub,
        payload,
    })
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SdpFingerprint {
    pub hash: String,
    /// Colon-separated upper-case hex, as in the SDP.
    pub value: String,
}

/// All `a=fingerprint:<hash> <hex>` lines (session and media level), de-duplicated, in order.
pub fn sdp_fingerprints(sdp: String) -> Vec<SdpFingerprint> {
    let mut out: Vec<SdpFingerprint> = Vec::new();
    for line in sdp.lines() {
        let l = line.trim();
        if let Some(rest) = l.strip_prefix("a=fingerprint:") {
            let mut it = rest.split_whitespace();
            if let (Some(h), Some(v)) = (it.next(), it.next()) {
                let f = SdpFingerprint { hash: h.to_ascii_lowercase(), value: v.to_ascii_uppercase() };
                if !out.contains(&f) {
                    out.push(f);
                }
            }
        }
    }
    out
}

/// Fails unless the SDP has at least one fingerprint and every one is in `allowed` ("sha-256 AB:CD..").
/// Use after the signed signal that carried the SDP verified: a rewritten SDP will not match.
pub fn sdp_fingerprints_match(sdp: String, allowed: Vec<String>) -> bool {
    let fps = sdp_fingerprints(sdp);
    !fps.is_empty() && fps.iter().all(|f| allowed.iter().any(|a| a.eq_ignore_ascii_case(&format!("{} {}", f.hash, f.value))))
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Party {
        ask: KeyPair,
        sig: KeyPair,
        hp: KeyPair,
        cred: Vec<u8>,
    }
    fn party(uid: &str) -> Party {
        let ask = ask_generate();
        let sig = device_sig_generate();
        let hp = device_hpke_generate().unwrap();
        let cred = sign_device_credential(ask.secret.clone(), uid.into(), sig.public.clone(), hp.public.clone(), 1).unwrap();
        Party { ask, sig, hp, cred }
    }

    #[test]
    fn signal_roundtrip_and_failures() {
        let a = party("alice");
        let b = party("bob");
        let pins = vec![PinnedAsk { user_id: "alice".into(), ask_pub: a.ask.public.clone() }];
        let aad = b"call1|devA|devB|offer".to_vec();
        let s = seal_signal(b.hp.public.clone(), a.sig.secret.clone(), a.cred.clone(), b"v=0 offer".to_vec(), aad.clone()).unwrap();
        let o = open_signal(b.hp.secret.clone(), b.hp.public.clone(), s.clone(), aad.clone(), pins.clone()).unwrap();
        assert_eq!(o.payload, b"v=0 offer");
        assert_eq!(o.sender_user_id, "alice");
        assert_eq!(o.sender_device_sig_pub, a.sig.public);
        // wrong aad
        assert!(open_signal(b.hp.secret.clone(), b.hp.public.clone(), s.clone(), b"x".to_vec(), pins.clone()).is_err());
        // wrong recipient
        let c = party("carol");
        assert!(open_signal(c.hp.secret.clone(), c.hp.public.clone(), s.clone(), aad.clone(), pins.clone()).is_err());
        // unknown sender ASK / wrong ASK pinned
        assert!(open_signal(b.hp.secret.clone(), b.hp.public.clone(), s.clone(), aad.clone(), vec![]).is_err());
        let bad = vec![PinnedAsk { user_id: "alice".into(), ask_pub: c.ask.public.clone() }];
        assert!(open_signal(b.hp.secret.clone(), b.hp.public.clone(), s, aad.clone(), bad).is_err());
        // a signal signed by a key that is not in the credential must fail
        let rogue = device_sig_generate();
        let s2 = seal_signal(b.hp.public.clone(), rogue.secret, a.cred.clone(), b"x".to_vec(), aad.clone()).unwrap();
        assert!(open_signal(b.hp.secret.clone(), b.hp.public.clone(), s2, aad, pins).unwrap_err().contains("signature"));
    }

    #[test]
    fn fingerprints() {
        let sdp = "v=0\r\na=fingerprint:sha-256 ab:cd:01\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\na=fingerprint:SHA-256 AB:CD:01\r\nm=video 9\r\na=fingerprint:sha-384 11:22\r\n";
        let f = sdp_fingerprints(sdp.into());
        assert_eq!(f.len(), 2);
        assert_eq!(f[0], SdpFingerprint { hash: "sha-256".into(), value: "AB:CD:01".into() });
        assert!(sdp_fingerprints_match(sdp.into(), vec!["sha-256 AB:CD:01".into(), "sha-384 11:22".into()]));
        assert!(!sdp_fingerprints_match(sdp.into(), vec!["sha-256 AB:CD:01".into()]));
        assert!(!sdp_fingerprints_match("v=0".into(), vec![]));
    }
}
