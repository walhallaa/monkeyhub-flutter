//! monkeyhub patch: notification-extension decrypt, a C ABI (and a JNI shim on Android) over
//! `mh_crypto`. NOT part of the flutter_rust_bridge surface: every item is `frb(ignore)`d and
//! none of it is called from Dart. docs/design/e2ee.html 10.2 and 24.
//!
//! One call opens the keystore, decrypts ONE message with `MlsEngine::decrypt_staged` (which parks
//! the plaintext in the encrypted store in the same transaction, so the app imports it instead of
//! decrypting again) and closes. Never panics across the boundary.
//!
//! `group_ref` is what the push carries: the UTF-8 bytes of the Convex `mlsGroups` id. The MLS group
//! id bytes behind it are read from the keystore meta entry `app.group.<id>` that the app writes
//! (`E2eeService._groupMeta`), so a group this device never joined fails here, state untouched.
//!
//! Output buffer (`mh_nse_decrypt`): `u32 BE sender_len ‖ sender_user_id (UTF-8) ‖ plaintext`.
//! Free it with `mh_nse_free(ptr, len)`.
//!
//! Return codes: 0 ok, 1 bad argument, 2 keystore could not be opened, 3 decrypt failed (state
//! untouched), 4 staged backlog full (state untouched; the app decrypts it itself), 5 panic.

use mh_crypto::engine::MlsEngine;
use std::panic::{catch_unwind, AssertUnwindSafe};

/// Staged entries the app has not imported yet before the extension stops decrypting.
pub const NSE_MAX_BACKLOG: u64 = 200;

pub const NSE_OK: i32 = 0;
pub const NSE_BAD_ARG: i32 = 1;
pub const NSE_OPEN: i32 = 2;
pub const NSE_DECRYPT: i32 = 3;
pub const NSE_BACKLOG: i32 = 4;
pub const NSE_PANIC: i32 = 5;

/// Pure core, shared by the C and JNI entry points and the tests.
pub fn nse_decrypt(path: &str, key: &[u8], group_ref: &[u8], ct: &[u8]) -> Result<Vec<u8>, i32> {
    if path.is_empty() || key.len() != 32 || group_ref.is_empty() || ct.is_empty() {
        return Err(NSE_BAD_ARG);
    }
    let run = || -> Result<Vec<u8>, i32> {
        let engine = MlsEngine::open(path.to_string(), key.to_vec()).map_err(|_| NSE_OPEN)?;
        let name = format!("app.group.{}", std::str::from_utf8(group_ref).map_err(|_| NSE_BAD_ARG)?);
        let mls_id = engine.meta_get(name).map_err(|_| NSE_DECRYPT)?.ok_or(NSE_DECRYPT)?;
        let d = engine
            .decrypt_staged(mls_id, ct.to_vec(), NSE_MAX_BACKLOG)
            .map_err(|e| if e.contains("backlog full") { NSE_BACKLOG } else { NSE_DECRYPT })?;
        let mut out = Vec::with_capacity(4 + d.sender_user_id.len() + d.plaintext.len());
        out.extend_from_slice(&(d.sender_user_id.len() as u32).to_be_bytes());
        out.extend_from_slice(d.sender_user_id.as_bytes());
        out.extend_from_slice(&d.plaintext);
        Ok(out)
    };
    catch_unwind(AssertUnwindSafe(run)).unwrap_or(Err(NSE_PANIC))
}

/// # Safety
/// Every pointer must be valid for its length; `keystore_path` is a NUL-terminated UTF-8 string;
/// `out`/`out_len` must be writable. On success `*out` must be released with `mh_nse_free`.
#[no_mangle]
#[flutter_rust_bridge::frb(ignore)]
pub unsafe extern "C" fn mh_nse_decrypt(
    keystore_path: *const std::os::raw::c_char,
    key: *const u8,
    key_len: usize,
    group_id: *const u8,
    group_id_len: usize,
    ct: *const u8,
    ct_len: usize,
    out: *mut *mut u8,
    out_len: *mut usize,
) -> i32 {
    if keystore_path.is_null() || key.is_null() || group_id.is_null() || ct.is_null() || out.is_null() || out_len.is_null() {
        return NSE_BAD_ARG;
    }
    *out = std::ptr::null_mut();
    *out_len = 0;
    let Ok(path) = std::ffi::CStr::from_ptr(keystore_path).to_str() else { return NSE_BAD_ARG };
    let r = nse_decrypt(
        path,
        std::slice::from_raw_parts(key, key_len),
        std::slice::from_raw_parts(group_id, group_id_len),
        std::slice::from_raw_parts(ct, ct_len),
    );
    match r {
        Ok(buf) => {
            let boxed = buf.into_boxed_slice();
            *out_len = boxed.len();
            *out = Box::into_raw(boxed) as *mut u8;
            NSE_OK
        }
        Err(code) => code,
    }
}

/// # Safety
/// `ptr`/`len` must be exactly what `mh_nse_decrypt` returned, freed once.
#[no_mangle]
#[flutter_rust_bridge::frb(ignore)]
pub unsafe extern "C" fn mh_nse_free(ptr: *mut u8, len: usize) {
    if !ptr.is_null() {
        drop(Box::from_raw(std::slice::from_raw_parts_mut(ptr, len)));
    }
}

/// Android: `E2eeNse.decrypt(path, key, groupId, ct): ByteArray?` in package
/// `com.walhallaa.chattest20241220`. Returns null on any failure (the code is logged by Kotlin
/// only as "failed": a code would only help an attacker tell states apart on a log).
#[cfg(target_os = "android")]
mod android {
    use jni::objects::{JByteArray, JClass, JString};
    use jni::sys::jbyteArray;
    use jni::JNIEnv;

    #[no_mangle]
    #[flutter_rust_bridge::frb(ignore)]
    pub extern "system" fn Java_com_walhallaa_chattest20241220_E2eeNse_nativeDecrypt<'l>(
        mut env: JNIEnv<'l>,
        _class: JClass<'l>,
        path: JString<'l>,
        key: JByteArray<'l>,
        group_id: JByteArray<'l>,
        ct: JByteArray<'l>,
    ) -> jbyteArray {
        let run = |env: &mut JNIEnv<'l>| -> Option<jbyteArray> {
            let path: String = env.get_string(&path).ok()?.into();
            let key = env.convert_byte_array(&key).ok()?;
            let gid = env.convert_byte_array(&group_id).ok()?;
            let ct = env.convert_byte_array(&ct).ok()?;
            let out = super::nse_decrypt(&path, &key, &gid, &ct).ok()?;
            Some(env.byte_array_from_slice(&out).ok()?.into_raw())
        };
        std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run(&mut env)))
            .ok()
            .flatten()
            .unwrap_or(std::ptr::null_mut())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use mh_crypto::engine::MlsEngine;
    use mh_crypto::identity::{ask_generate, PinnedAsk};
    use mh_crypto::suite::SUITE_CLASSIC;

    const KEY: [u8; 32] = [7u8; 32];

    struct U {
        id: &'static str,
        ask: mh_crypto::identity::KeyPair,
    }
    fn dev(u: &U, path: Option<&str>) -> MlsEngine {
        let e = match path {
            Some(p) => MlsEngine::open(p.into(), KEY.to_vec()).unwrap(),
            None => MlsEngine::open_in_memory(KEY.to_vec()).unwrap(),
        };
        e.ensure_device_keys().unwrap();
        e.set_ask(u.ask.secret.clone()).unwrap();
        e.issue_own_credential(u.id.into(), 1).unwrap();
        e
    }

    /// alice (in memory) -> bob (file). Returns bob's path, group id and three ciphertexts.
    fn setup(dir: &std::path::Path) -> (String, Vec<u8>, Vec<Vec<u8>>, MlsEngine) {
        let (alice, bob) = (U { id: "alice", ask: ask_generate() }, U { id: "bob", ask: ask_generate() });
        let path = dir.join("k.sqlite").to_string_lossy().to_string();
        let a = dev(&alice, None);
        let b = dev(&bob, Some(&path));
        let pins = vec![
            PinnedAsk { user_id: "alice".into(), ask_pub: alice.ask.public.clone() },
            PinnedAsk { user_id: "bob".into(), ask_pub: bob.ask.public.clone() },
        ];
        let g = b"g".to_vec();
        a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
        let kp = b.generate_key_packages(1, SUITE_CLASSIC).unwrap().remove(0).key_package;
        let out = a.add_members(g.clone(), vec![kp], pins.clone()).unwrap();
        a.merge_pending_commit(g.clone()).unwrap();
        b.process_welcome(out.welcome.unwrap(), pins).unwrap();
        b.meta_put("app.group.convexGroup1".into(), g.clone()).unwrap();
        let cts = ["hi", "there", "again"].iter().map(|t| a.encrypt(g.clone(), t.as_bytes().to_vec(), None).unwrap().ciphertext).collect();
        (path, g, cts, b)
    }

    #[test]
    fn rust_core_decrypts_once_and_stages() {
        let dir = tempfile::tempdir().unwrap();
        let (path, g, cts, app) = setup(dir.path());
        let r = b"convexGroup1";
        let out = nse_decrypt(&path, &KEY, r, &cts[0]).unwrap();
        let n = u32::from_be_bytes(out[..4].try_into().unwrap()) as usize;
        assert_eq!(&out[4..4 + n], b"alice");
        assert_eq!(&out[4 + n..], b"hi");
        // consumed for the app, staged for it
        assert!(app.decrypt(g.clone(), cts[0].clone()).is_err());
        assert!(app.meta_get("nse/e/1".into()).unwrap().is_some());
        // bad inputs and a wrong key never panic and never consume
        assert_eq!(nse_decrypt(&path, &KEY[..31], r, &cts[1]), Err(NSE_BAD_ARG));
        // a wrong key only shows at the first read, so it reports as a decrypt failure
        assert_eq!(nse_decrypt(&path, &[1u8; 32], r, &cts[1]), Err(NSE_DECRYPT));
        assert_eq!(nse_decrypt(&path, &KEY, r, &[9, 9, 9]), Err(NSE_DECRYPT));
        assert_eq!(nse_decrypt(&path, &KEY, b"unknownGroup", &cts[1]), Err(NSE_DECRYPT));
        assert_eq!(app.decrypt(g, cts[1].clone()).unwrap().plaintext, b"there");
    }

    #[test]
    fn c_abi_round_trips_and_frees() {
        let dir = tempfile::tempdir().unwrap();
        let (path, _g, cts, _app) = setup(dir.path());
        let g = b"convexGroup1".to_vec();
        let cpath = std::ffi::CString::new(path).unwrap();
        let (mut out, mut len) = (std::ptr::null_mut::<u8>(), 0usize);
        let rc = unsafe {
            mh_nse_decrypt(cpath.as_ptr(), KEY.as_ptr(), 32, g.as_ptr(), g.len(), cts[2].as_ptr(), cts[2].len(), &mut out, &mut len)
        };
        assert_eq!(rc, NSE_OK);
        let buf = unsafe { std::slice::from_raw_parts(out, len) }.to_vec();
        assert_eq!(&buf[buf.len() - 5..], b"again");
        unsafe { mh_nse_free(out, len) };
        // null pointers are refused, not dereferenced
        let rc = unsafe { mh_nse_decrypt(std::ptr::null(), KEY.as_ptr(), 32, g.as_ptr(), g.len(), cts[2].as_ptr(), cts[2].len(), &mut out, &mut len) };
        assert_eq!(rc, NSE_BAD_ARG);
        // replay of the consumed message: decrypt failure, buffer stays null
        let rc = unsafe {
            mh_nse_decrypt(cpath.as_ptr(), KEY.as_ptr(), 32, g.as_ptr(), g.len(), cts[2].as_ptr(), cts[2].len(), &mut out, &mut len)
        };
        assert_eq!((rc, out.is_null(), len), (NSE_DECRYPT, true, 0));
    }
}
