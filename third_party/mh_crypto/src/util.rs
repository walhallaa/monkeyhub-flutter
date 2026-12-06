//! Small shared helpers: randomness, HKDF/HMAC, AES-256-GCM wrap, Padmé padding.

use aes_gcm::aead::{Aead, KeyInit, Payload};
use aes_gcm::{Aes256Gcm, Nonce};
use hkdf::Hkdf;
use hmac::{Hmac, Mac};
use rand_core::{OsRng, RngCore};
use sha2::Sha256;

pub type Res<T> = Result<T, String>;

pub fn rand_bytes<const N: usize>() -> [u8; N] {
    let mut b = [0u8; N];
    OsRng.fill_bytes(&mut b);
    b
}

pub fn rand_vec(n: usize) -> Vec<u8> {
    let mut b = vec![0u8; n];
    OsRng.fill_bytes(&mut b);
    b
}

pub fn hmac_sha256(key: &[u8], parts: &[&[u8]]) -> [u8; 32] {
    let mut m = <Hmac<Sha256> as hmac::KeyInit>::new_from_slice(key).expect("hmac accepts any key length");
    for p in parts {
        m.update(p);
    }
    m.finalize().into_bytes().into()
}

pub fn hkdf_sha256(ikm: &[u8], salt: Option<&[u8]>, info: &[u8], out: &mut [u8]) -> Res<()> {
    Hkdf::<Sha256>::new(salt, ikm)
        .expand(info, out)
        .map_err(|_| "hkdf: bad output length".to_string())
}

pub fn hkdf32(ikm: &[u8], info: &[u8]) -> [u8; 32] {
    let mut o = [0u8; 32];
    hkdf_sha256(ikm, None, info, &mut o).expect("32 bytes is valid");
    o
}

pub fn sha256(data: &[u8]) -> [u8; 32] {
    use sha2::Digest;
    Sha256::digest(data).into()
}

/// AES-256-GCM seal with a random nonce. Output = nonce(12) | ct | tag(16).
pub fn aead_seal(key: &[u8], aad: &[u8], pt: &[u8]) -> Res<Vec<u8>> {
    aead_seal_with_nonce(key, &rand_bytes::<12>(), aad, pt)
}

pub fn aead_seal_with_nonce(key: &[u8], nonce: &[u8; 12], aad: &[u8], pt: &[u8]) -> Res<Vec<u8>> {
    let c = Aes256Gcm::new_from_slice(key).map_err(|_| "aead: key must be 32 bytes".to_string())?;
    let ct = c
        .encrypt(&Nonce::from(*nonce), Payload { msg: pt, aad })
        .map_err(|_| "aead: seal failed".to_string())?;
    let mut out = Vec::with_capacity(12 + ct.len());
    out.extend_from_slice(nonce);
    out.extend_from_slice(&ct);
    Ok(out)
}

pub fn aead_open(key: &[u8], aad: &[u8], blob: &[u8]) -> Res<Vec<u8>> {
    if blob.len() < 12 + 16 {
        return Err("aead: blob too short".into());
    }
    let c = Aes256Gcm::new_from_slice(key).map_err(|_| "aead: key must be 32 bytes".to_string())?;
    c.decrypt(&Nonce::from(<[u8; 12]>::try_from(&blob[..12]).expect("len checked")), Payload { msg: &blob[12..], aad })
        .map_err(|_| "aead: authentication failed".to_string())
}

/// Padmé (Nikitin et al., PETS 2019): pads a length so at most ~12% (and
/// asymptotically less) of the length leaks. Returns the padded length >= len.
pub fn padme(len: u64) -> u64 {
    if len < 2 {
        return len;
    }
    let e = 63 - len.leading_zeros() as u64; // floor(log2 len)
    let s = (63 - e.leading_zeros() as u64) + 1; // floor(log2 e) + 1
    let last_bits = e - s;
    let mask = (1u64 << last_bits) - 1;
    (len + mask) & !mask
}

/// Message padding: u32 BE length | plaintext | zeros, total = padme(4 + len).
pub fn pad_message(pt: &[u8]) -> Vec<u8> {
    let total = padme(4 + pt.len() as u64) as usize;
    let mut out = Vec::with_capacity(total);
    out.extend_from_slice(&(pt.len() as u32).to_be_bytes());
    out.extend_from_slice(pt);
    out.resize(total, 0);
    out
}

pub fn unpad_message(padded: &[u8]) -> Res<Vec<u8>> {
    if padded.len() < 4 {
        return Err("pad: too short".into());
    }
    let n = u32::from_be_bytes(padded[..4].try_into().unwrap()) as usize;
    if 4 + n > padded.len() {
        return Err("pad: bad length".into());
    }
    if padded[4 + n..].iter().any(|b| *b != 0) {
        return Err("pad: non-zero padding".into());
    }
    Ok(padded[4..4 + n].to_vec())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn padme_known_values() {
        assert_eq!(padme(0), 0);
        assert_eq!(padme(1), 1);
        assert_eq!(padme(9), 10);
        assert_eq!(padme(100), 104);
        assert_eq!(padme(1000), 1024);
        for l in [3u64, 17, 255, 4096, 100_000, 5_000_000] {
            let p = padme(l);
            assert!(p >= l);
            assert!((p - l) as f64 <= 0.12 * l as f64 + 1.0, "{l} -> {p}");
        }
    }

    #[test]
    fn pad_roundtrip() {
        for n in [0usize, 1, 5, 100, 1000] {
            let pt = vec![7u8; n];
            let p = pad_message(&pt);
            assert!(p.len() as u64 == padme(4 + n as u64));
            assert_eq!(unpad_message(&p).unwrap(), pt);
        }
    }

    #[test]
    fn aead_roundtrip_and_tamper() {
        let k = rand_bytes::<32>();
        let mut b = aead_seal(&k, b"aad", b"hello").unwrap();
        assert_eq!(aead_open(&k, b"aad", &b).unwrap(), b"hello");
        assert!(aead_open(&k, b"other", &b).is_err());
        let l = b.len();
        b[l - 1] ^= 1;
        assert!(aead_open(&k, b"aad", &b).is_err());
    }
}
