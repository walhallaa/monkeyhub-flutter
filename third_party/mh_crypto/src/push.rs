//! Push envelope v1 (docs/design/e2ee.html section 10.1b).
//! e = base64(nonce12 | AES-256-GCM ciphertext | tag16), AAD = "mh-push-v1".

use crate::util::*;
use base64::engine::general_purpose::STANDARD as B64;
use base64::Engine;

pub const PUSH_AAD: &[u8] = b"mh-push-v1";

/// Seal an inner plaintext (UTF-8 JSON) into the `e` string.
pub fn push_seal(push_key: Vec<u8>, plaintext: Vec<u8>) -> Res<String> {
    Ok(B64.encode(aead_seal(&push_key, PUSH_AAD, &plaintext)?))
}

/// Deterministic variant for test vectors only.
pub fn push_seal_with_nonce(push_key: Vec<u8>, nonce: Vec<u8>, plaintext: Vec<u8>) -> Res<String> {
    let n: [u8; 12] = nonce.try_into().map_err(|_| "nonce must be 12 bytes".to_string())?;
    Ok(B64.encode(aead_seal_with_nonce(&push_key, &n, PUSH_AAD, &plaintext)?))
}

/// Open the `e` string. Returns the inner plaintext bytes.
pub fn push_open(push_key: Vec<u8>, e: String) -> Res<Vec<u8>> {
    let blob = B64.decode(e.trim()).map_err(|_| "push: bad base64".to_string())?;
    aead_open(&push_key, PUSH_AAD, &blob)
}

/// apns thread-id: hex(HMAC-SHA256(key, "thread:" + roomId))[0:16]
pub fn push_thread_id(push_key: Vec<u8>, room_id: String) -> String {
    hex(&hmac_sha256(&push_key, &[b"thread:", room_id.as_bytes()]))[..16].to_string()
}

/// apns-collapse-id: hex(HMAC-SHA256(key, "collapse:" + id))[0:32]
pub fn push_collapse_id(push_key: Vec<u8>, id: String) -> String {
    hex(&hmac_sha256(&push_key, &[b"collapse:", id.as_bytes()]))[..32].to_string()
}

pub fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{x:02x}")).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn vector() -> serde_json::Value {
        let key: Vec<u8> = (0u8..32).collect();
        let nonce: Vec<u8> = (100u8..112).collect();
        let pt = br#"{"v":1,"t":"Ayse","b":"merhaba","d":{"roomId":"r1","messageId":"m1"}}"#.to_vec();
        let e = push_seal_with_nonce(key.clone(), nonce.clone(), pt.clone()).unwrap();
        serde_json::json!({
            "description": "MonkeyHub push envelope v1: e = base64(nonce12 | AES-256-GCM(key, nonce, aad=\"mh-push-v1\", plaintext) | tag16)",
            "aad_utf8": "mh-push-v1",
            "key_hex": hex(&key),
            "nonce_hex": hex(&nonce),
            "plaintext_utf8": String::from_utf8(pt).unwrap(),
            "e": e,
            "thread_id_for_room_r1": push_thread_id(key.clone(), "r1".into()),
            "collapse_id_for_m1": push_collapse_id(key, "m1".into()),
        })
    }

    #[test]
    fn roundtrip() {
        let k = rand_vec(32);
        let e = push_seal(k.clone(), b"{\"v\":1}".to_vec()).unwrap();
        assert_eq!(push_open(k.clone(), e.clone()).unwrap(), b"{\"v\":1}");
        assert!(push_open(rand_vec(32), e).is_err());
    }

    /// Writes tests/vectors/push_envelope_v1.json when MH_WRITE_VECTORS=1; otherwise
    /// asserts the committed file still matches and that open() decodes it.
    #[test]
    fn vector_file() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/tests/vectors/push_envelope_v1.json");
        let v = vector();
        if std::env::var("MH_WRITE_VECTORS").is_ok() {
            std::fs::write(path, serde_json::to_string_pretty(&v).unwrap() + "\n").unwrap();
        }
        let on_disk: serde_json::Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
        assert_eq!(on_disk, v);
        let key: Vec<u8> = (0u8..32).collect();
        let pt = push_open(key, on_disk["e"].as_str().unwrap().to_string()).unwrap();
        assert_eq!(String::from_utf8(pt).unwrap(), on_disk["plaintext_utf8"].as_str().unwrap());
    }
}
