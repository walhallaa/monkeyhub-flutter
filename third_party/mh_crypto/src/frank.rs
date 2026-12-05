//! Message franking: HMAC-SHA256 over length-prefixed fields.

use crate::util::*;
use subtle::ConstantTimeEq;

fn lp(x: &[u8]) -> Vec<u8> {
    let mut v = (x.len() as u32).to_be_bytes().to_vec();
    v.extend_from_slice(x);
    v
}

/// tag = HMAC-SHA256(frank_key, "mh-frank-v1" | lp(room) | lp(sender) | lp(message) | lp(plaintext))
pub fn frank(frank_key: Vec<u8>, plaintext: Vec<u8>, room_id: String, sender_id: String, message_id: String) -> Vec<u8> {
    let (r, s, m, p) = (lp(room_id.as_bytes()), lp(sender_id.as_bytes()), lp(message_id.as_bytes()), lp(&plaintext));
    hmac_sha256(&frank_key, &[b"mh-frank-v1", &r, &s, &m, &p]).to_vec()
}

pub fn frank_verify(frank_key: Vec<u8>, plaintext: Vec<u8>, room_id: String, sender_id: String, message_id: String, tag: Vec<u8>) -> bool {
    let want = frank(frank_key, plaintext, room_id, sender_id, message_id);
    want.ct_eq(&tag).into()
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn frank_roundtrip() {
        let k = rand_vec(32);
        let t = frank(k.clone(), b"hi".to_vec(), "r".into(), "s".into(), "m".into());
        assert_eq!(t.len(), 32);
        assert!(frank_verify(k.clone(), b"hi".to_vec(), "r".into(), "s".into(), "m".into(), t.clone()));
        assert!(!frank_verify(k.clone(), b"hi!".to_vec(), "r".into(), "s".into(), "m".into(), t.clone()));
        assert!(!frank_verify(k.clone(), b"hi".to_vec(), "r".into(), "s2".into(), "m".into(), t.clone()));
        // field boundary ambiguity must not collide
        let a = frank(k.clone(), b"x".to_vec(), "ab".into(), "c".into(), "m".into());
        let b = frank(k, b"x".to_vec(), "a".into(), "bc".into(), "m".into());
        assert_ne!(a, b);
    }
}
