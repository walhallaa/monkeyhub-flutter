//! Archive key / recovery phrase (section 14).
//! wrapKey = HKDF-SHA256(ikm = normalized phrase, info = "mh-archive-v1"); AK and ASK are
//! wrapped with AES-256-GCM under it. PDK = HKDF(AK, "mh-personal-v1").
//! The phrase carries 132 bits, so no password stretching is needed.

use crate::util::*;
use unicode_normalization::UnicodeNormalization;

/// NFKD, lowercase, trimmed, whitespace collapsed to single spaces.
pub fn normalize_phrase(phrase: &str) -> String {
    let n: String = phrase.nfkd().collect::<String>().to_lowercase();
    n.split_whitespace().collect::<Vec<_>>().join(" ")
}

pub fn derive_wrap_key(phrase: String) -> Vec<u8> {
    hkdf32(normalize_phrase(&phrase).as_bytes(), b"mh-archive-v1").to_vec()
}

pub fn generate_archive_key() -> Vec<u8> {
    rand_vec(32)
}

pub fn personal_data_key(archive_key: Vec<u8>) -> Vec<u8> {
    hkdf32(&archive_key, b"mh-personal-v1").to_vec()
}

fn wrap(wrap_key: &[u8], label: &str, secret: &[u8]) -> Res<Vec<u8>> {
    aead_seal(wrap_key, label.as_bytes(), secret)
}

pub fn wrap_archive_key(wrap_key: Vec<u8>, archive_key: Vec<u8>) -> Res<Vec<u8>> {
    wrap(&wrap_key, "mh-wrap-ak-v1", &archive_key)
}
pub fn unwrap_archive_key(wrap_key: Vec<u8>, wrapped: Vec<u8>) -> Res<Vec<u8>> {
    aead_open(&wrap_key, b"mh-wrap-ak-v1", &wrapped)
}
pub fn wrap_ask(wrap_key: Vec<u8>, ask_secret: Vec<u8>) -> Res<Vec<u8>> {
    wrap(&wrap_key, "mh-wrap-ask-v1", &ask_secret)
}
pub fn unwrap_ask(wrap_key: Vec<u8>, wrapped: Vec<u8>) -> Res<Vec<u8>> {
    aead_open(&wrap_key, b"mh-wrap-ask-v1", &wrapped)
}

/// Wrap an epoch history key under AK for e2eeHistoryKeys (AAD binds group id and epoch).
pub fn wrap_history_key(archive_key: Vec<u8>, group_id: Vec<u8>, epoch: u64, history_key: Vec<u8>) -> Res<Vec<u8>> {
    aead_seal(&archive_key, &history_aad(&group_id, epoch), &history_key)
}
pub fn unwrap_history_key(archive_key: Vec<u8>, group_id: Vec<u8>, epoch: u64, wrapped: Vec<u8>) -> Res<Vec<u8>> {
    aead_open(&archive_key, &history_aad(&group_id, epoch), &wrapped)
}
fn history_aad(gid: &[u8], epoch: u64) -> Vec<u8> {
    let mut a = b"mh-history-wrap-v1".to_vec();
    a.extend_from_slice(&(gid.len() as u32).to_be_bytes());
    a.extend_from_slice(gid);
    a.extend_from_slice(&epoch.to_be_bytes());
    a
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn phrase_normalization_and_wrap() {
        let a = derive_wrap_key("Correct  Horse battery STAPLE".into());
        let b = derive_wrap_key("  correct horse battery staple ".into());
        assert_eq!(a, b);
        assert_ne!(a, derive_wrap_key("correct horse battery stapl".into()));
        let ak = generate_archive_key();
        let w = wrap_archive_key(a.clone(), ak.clone()).unwrap();
        assert_eq!(unwrap_archive_key(b.clone(), w.clone()).unwrap(), ak);
        assert!(unwrap_ask(b, w).is_err(), "AK blob must not open as ASK (label separation)");
        assert_ne!(personal_data_key(ak.clone()), ak);
        assert_eq!(personal_data_key(ak.clone()), personal_data_key(ak));
    }
    #[test]
    fn history_key_wrap_binds_epoch() {
        let ak = generate_archive_key();
        let hk = rand_vec(32);
        let w = wrap_history_key(ak.clone(), b"g".to_vec(), 3, hk.clone()).unwrap();
        assert_eq!(unwrap_history_key(ak.clone(), b"g".to_vec(), 3, w.clone()).unwrap(), hk);
        assert!(unwrap_history_key(ak, b"g".to_vec(), 4, w).is_err());
    }
}
