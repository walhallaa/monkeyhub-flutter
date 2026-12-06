// monkeyhub patch: E2EE bridge. A thin, flutter_rust_bridge-friendly wrapper over the
// standalone `mh_crypto` crate (third_party/mh_crypto). See docs/design/e2ee.html section 5
// and third_party/convex_flutter/PATCHES.md.
//
// Rules for this file:
//  * Plain `pub fn` (not `#[frb(sync)]`): frb runs them on its worker pool and Dart sees a
//    Future, so no crypto or SQLite ever runs on the UI isolate.
//  * mh_crypto's own types are never exposed (the other crate may change under us); every
//    payload is mirrored here as a plain struct / Vec<u8>. Epochs and lengths are i64 so Dart
//    gets `int`, not `BigInt`.
//  * Errors cross as anyhow strings (Dart `AnyhowException`).
//  * Every name is prefixed `E2ee` / `e2ee_` so the generated Dart cannot collide with the
//    Convex client's names.

use anyhow::{anyhow, Result};
use mh_crypto::engine as eng;
use mh_crypto::identity::PinnedAsk;
use mh_crypto::{archive, frank, identity, media, push};

fn m<T>(r: std::result::Result<T, String>) -> Result<T> {
    r.map_err(|s| anyhow!(s))
}

fn n(v: u64) -> i64 {
    i64::try_from(v).unwrap_or(i64::MAX)
}

fn u(v: i64, what: &str) -> Result<u64> {
    u64::try_from(v).map_err(|_| anyhow!("{what} must not be negative"))
}

// ---- plain data ----------------------------------------------------------------------------

/// A user's account signing key the caller trusts. Passed on every call that verifies
/// credentials; the Rust side holds no pin state.
#[derive(Clone, Debug)]
pub struct E2eePinnedAsk {
    pub user_id: String,
    pub ask_pub: Vec<u8>,
}

fn pins(p: Vec<E2eePinnedAsk>) -> Vec<PinnedAsk> {
    p.into_iter().map(|x| PinnedAsk { user_id: x.user_id, ask_pub: x.ask_pub }).collect()
}

#[derive(Clone, Debug)]
pub struct E2eeKeyPair {
    pub secret: Vec<u8>,
    pub public: Vec<u8>,
}

#[derive(Clone, Debug)]
pub struct E2eeDeviceKeys {
    pub sig_pub: Vec<u8>,
    pub hpke_pub: Vec<u8>,
}

#[derive(Clone, Debug)]
pub struct E2eeKeyPackage {
    pub key_package: Vec<u8>,
    pub hash_ref: Vec<u8>,
    pub last_resort: bool,
}

#[derive(Clone, Debug)]
pub struct E2eeMember {
    pub leaf_index: u32,
    pub user_id: String,
    pub device_sig_pub: Vec<u8>,
    pub device_hpke_pub: Vec<u8>,
    pub is_self: bool,
}

#[derive(Clone, Debug)]
pub struct E2eeCommit {
    pub commit: Vec<u8>,
    pub welcome: Option<Vec<u8>>,
    pub epoch_before: i64,
    /// GroupInfo for the epoch this PENDING commit creates (post it, then merge or discard).
    pub group_info: Option<Vec<u8>>,
}

#[derive(Clone, Debug)]
pub struct E2eeJoin {
    pub group_id: Vec<u8>,
    pub epoch: i64,
    pub members: Vec<E2eeMember>,
}

/// `external_join` result: the group joined plus the commit to post (pending until merged).
#[derive(Clone, Debug)]
pub struct E2eeExternalJoin {
    pub group_id: Vec<u8>,
    pub commit: E2eeCommit,
}

#[derive(Clone, Debug)]
pub struct E2eeEncrypted {
    pub ciphertext: Vec<u8>,
    pub epoch: i64,
    pub history_ciphertext: Option<Vec<u8>>,
}

#[derive(Clone, Debug)]
pub struct E2eeDecrypted {
    pub plaintext: Vec<u8>,
    pub sender_user_id: String,
    pub sender_leaf_index: u32,
    pub epoch: i64,
}

/// One plaintext for [E2eeEngine::encrypt_batch].
#[derive(Clone, Debug)]
pub struct E2eeEncryptItem {
    pub plaintext: Vec<u8>,
    pub history_message_id: Option<String>,
}

/// One result of [E2eeEngine::decrypt_batch]: exactly one of `ok` / `error`
/// is set. A bad ciphertext fails alone; the rest of the batch still decrypts.
#[derive(Clone, Debug)]
pub struct E2eeDecryptResult {
    pub ok: Option<E2eeDecrypted>,
    pub error: Option<String>,
}

#[derive(Clone, Debug)]
pub struct E2eeCommitApplied {
    pub new_epoch: i64,
    pub added: Vec<E2eeMember>,
    pub removed: Vec<E2eeMember>,
    pub self_removed: bool,
}

#[derive(Clone, Debug)]
pub struct E2eeHistoryKey {
    pub epoch: i64,
    pub key: Vec<u8>,
}

#[derive(Clone, Debug)]
pub struct E2eeOpenedSignal {
    pub sender_user_id: String,
    pub sender_device_sig_pub: Vec<u8>,
    pub sender_device_hpke_pub: Vec<u8>,
    pub payload: Vec<u8>,
}

#[derive(Clone, Debug)]
pub struct E2eeMediaLayout {
    pub plain_len: i64,
    pub padded_len: i64,
    pub segments: i64,
    pub cipher_len: i64,
    pub header_len: u32,
    pub full_segment_cipher_len: u32,
}

#[derive(Clone, Debug)]
pub struct E2eeMediaInfo {
    pub plain_len: i64,
    pub padded_len: i64,
    pub cipher_len: i64,
    pub cipher_sha256: Vec<u8>,
}

/// Blob plus the numbers that go inside the message ciphertext.
#[derive(Clone, Debug)]
pub struct E2eeMediaEncrypted {
    pub blob: Vec<u8>,
    pub info: E2eeMediaInfo,
}

fn member(x: eng::MemberInfo) -> E2eeMember {
    E2eeMember {
        leaf_index: x.leaf_index,
        user_id: x.user_id,
        device_sig_pub: x.device_sig_pub,
        device_hpke_pub: x.device_hpke_pub,
        is_self: x.is_self,
    }
}

fn commit_out(x: eng::CommitOut) -> E2eeCommit {
    E2eeCommit { commit: x.commit, welcome: x.welcome, epoch_before: n(x.epoch_before), group_info: x.group_info }
}

fn kp_out(x: eng::KeyPackageOut) -> E2eeKeyPackage {
    E2eeKeyPackage { key_package: x.key_package, hash_ref: x.hash_ref, last_resort: x.last_resort }
}

fn keypair(x: identity::KeyPair) -> E2eeKeyPair {
    E2eeKeyPair { secret: x.secret, public: x.public }
}

// ---- the engine ----------------------------------------------------------------------------

/// One open keystore. `MlsEngine` already serialises its operations (one SQLite
/// `BEGIN IMMEDIATE` each, behind an internal mutex), so the handle needs no second lock; frb
/// wraps it in its own RwLock for the opaque pointer.
#[flutter_rust_bridge::frb(opaque)]
pub struct E2eeEngine {
    inner: eng::MlsEngine,
}

impl E2eeEngine {
    /// Opens (creating if needed) the SQLite keystore at `path`; `db_key` is 32 bytes from the
    /// platform keystore.
    pub fn open(path: String, db_key: Vec<u8>) -> Result<E2eeEngine> {
        Ok(E2eeEngine { inner: m(eng::MlsEngine::open(path, db_key))? })
    }

    pub fn open_in_memory(db_key: Vec<u8>) -> Result<E2eeEngine> {
        Ok(E2eeEngine { inner: m(eng::MlsEngine::open_in_memory(db_key))? })
    }

    // -- identity --
    pub fn ensure_device_keys(&self) -> Result<E2eeDeviceKeys> {
        let k = m(self.inner.ensure_device_keys())?;
        Ok(E2eeDeviceKeys { sig_pub: k.sig_pub, hpke_pub: k.hpke_pub })
    }

    pub fn device_keys(&self) -> Result<E2eeDeviceKeys> {
        let k = m(self.inner.device_keys())?;
        Ok(E2eeDeviceKeys { sig_pub: k.sig_pub, hpke_pub: k.hpke_pub })
    }

    /// Stores the account signing key (ASK) secret; returns its public half.
    pub fn set_ask(&self, ask_secret: Vec<u8>) -> Result<Vec<u8>> {
        m(self.inner.set_ask(ask_secret))
    }

    pub fn export_ask(&self) -> Result<Option<Vec<u8>>> {
        m(self.inner.export_ask())
    }

    pub fn sign_credential_for_device(
        &self,
        user_id: String,
        device_sig_pub: Vec<u8>,
        device_hpke_pub: Vec<u8>,
        created_at: i64,
    ) -> Result<Vec<u8>> {
        m(self.inner.sign_credential_for_device(user_id, device_sig_pub, device_hpke_pub, created_at))
    }

    pub fn issue_own_credential(&self, user_id: String, created_at: i64) -> Result<Vec<u8>> {
        m(self.inner.issue_own_credential(user_id, created_at))
    }

    pub fn install_credential(&self, credential: Vec<u8>, ask_pub: Vec<u8>) -> Result<()> {
        m(self.inner.install_credential(credential, ask_pub))
    }

    pub fn own_credential(&self) -> Result<Option<Vec<u8>>> {
        m(self.inner.own_credential())
    }

    pub fn meta_put(&self, name: String, value: Vec<u8>) -> Result<()> {
        m(self.inner.meta_put(name, value))
    }

    pub fn meta_get(&self, name: String) -> Result<Option<Vec<u8>>> {
        m(self.inner.meta_get(name))
    }

    // -- signals --
    pub fn seal_signal(&self, target_hpke_pub: Vec<u8>, plaintext: Vec<u8>, aad: Vec<u8>) -> Result<Vec<u8>> {
        m(self.inner.seal_signal(target_hpke_pub, plaintext, aad))
    }

    pub fn open_signal(&self, sealed: Vec<u8>, aad: Vec<u8>, pinned: Vec<E2eePinnedAsk>) -> Result<E2eeOpenedSignal> {
        let o = m(self.inner.open_signal(sealed, aad, pins(pinned)))?;
        Ok(E2eeOpenedSignal {
            sender_user_id: o.sender_user_id,
            sender_device_sig_pub: o.sender_device_sig_pub,
            sender_device_hpke_pub: o.sender_device_hpke_pub,
            payload: o.payload,
        })
    }

    // -- key packages --
    pub fn generate_key_packages(&self, count: u32, suite: u16) -> Result<Vec<E2eeKeyPackage>> {
        Ok(m(self.inner.generate_key_packages(count, suite))?.into_iter().map(kp_out).collect())
    }

    pub fn generate_last_resort_key_package(&self, suite: u16) -> Result<E2eeKeyPackage> {
        Ok(kp_out(m(self.inner.generate_last_resort_key_package(suite))?))
    }

    // -- groups --
    pub fn list_groups(&self) -> Result<Vec<Vec<u8>>> {
        m(self.inner.list_groups())
    }

    pub fn group_exists(&self, group_id: Vec<u8>) -> Result<bool> {
        m(self.inner.group_exists(group_id))
    }

    pub fn group_epoch(&self, group_id: Vec<u8>) -> Result<i64> {
        Ok(n(m(self.inner.group_epoch(group_id))?))
    }

    pub fn group_members(&self, group_id: Vec<u8>) -> Result<Vec<E2eeMember>> {
        Ok(m(self.inner.group_members(group_id))?.into_iter().map(member).collect())
    }

    pub fn create_group(&self, group_id: Vec<u8>, suite: u16) -> Result<()> {
        m(self.inner.create_group(group_id, suite))
    }

    pub fn delete_group(&self, group_id: Vec<u8>) -> Result<()> {
        m(self.inner.delete_group(group_id))
    }

    pub fn add_members(&self, group_id: Vec<u8>, key_packages: Vec<Vec<u8>>, pinned: Vec<E2eePinnedAsk>) -> Result<E2eeCommit> {
        Ok(commit_out(m(self.inner.add_members(group_id, key_packages, pins(pinned)))?))
    }

    pub fn remove_members(&self, group_id: Vec<u8>, leaf_indices: Vec<u32>) -> Result<E2eeCommit> {
        Ok(commit_out(m(self.inner.remove_members(group_id, leaf_indices))?))
    }

    /// ONE commit removing `leaf_indices` and adding `key_packages` (either may be empty, not both).
    /// Pending; the welcome (if any) is one message for every added device.
    pub fn change_members(&self, group_id: Vec<u8>, leaf_indices: Vec<u32>, key_packages: Vec<Vec<u8>>, pinned: Vec<E2eePinnedAsk>) -> Result<E2eeCommit> {
        Ok(commit_out(m(self.inner.change_members(group_id, leaf_indices, key_packages, pins(pinned)))?))
    }

    pub fn self_update(&self, group_id: Vec<u8>) -> Result<E2eeCommit> {
        Ok(commit_out(m(self.inner.self_update(group_id))?))
    }

    /// Returns the new epoch.
    pub fn merge_pending_commit(&self, group_id: Vec<u8>) -> Result<i64> {
        Ok(n(m(self.inner.merge_pending_commit(group_id))?))
    }

    pub fn discard_pending_commit(&self, group_id: Vec<u8>) -> Result<()> {
        m(self.inner.discard_pending_commit(group_id))
    }

    pub fn export_group_info(&self, group_id: Vec<u8>) -> Result<Vec<u8>> {
        m(self.inner.export_group_info(group_id))
    }

    pub fn process_welcome(&self, welcome: Vec<u8>, pinned: Vec<E2eePinnedAsk>) -> Result<E2eeJoin> {
        let j = m(self.inner.process_welcome(welcome, pins(pinned)))?;
        Ok(E2eeJoin { group_id: j.group_id, epoch: n(j.epoch), members: j.members.into_iter().map(member).collect() })
    }

    pub fn external_join(&self, group_info: Vec<u8>, pinned: Vec<E2eePinnedAsk>) -> Result<E2eeExternalJoin> {
        let (group_id, c) = m(self.inner.external_join(group_info, pins(pinned)))?;
        Ok(E2eeExternalJoin { group_id, commit: commit_out(c) })
    }

    pub fn process_commit(&self, group_id: Vec<u8>, commit: Vec<u8>, pinned: Vec<E2eePinnedAsk>) -> Result<E2eeCommitApplied> {
        let a = m(self.inner.process_commit(group_id, commit, pins(pinned)))?;
        Ok(E2eeCommitApplied {
            new_epoch: n(a.new_epoch),
            added: a.added.into_iter().map(member).collect(),
            removed: a.removed.into_iter().map(member).collect(),
            self_removed: a.self_removed,
        })
    }

    // -- messages --
    pub fn encrypt(&self, group_id: Vec<u8>, plaintext: Vec<u8>, history_message_id: Option<String>) -> Result<E2eeEncrypted> {
        let o = m(self.inner.encrypt(group_id, plaintext, history_message_id))?;
        Ok(E2eeEncrypted { ciphertext: o.ciphertext, epoch: n(o.epoch), history_ciphertext: o.history_ciphertext })
    }

    pub fn decrypt(&self, group_id: Vec<u8>, ciphertext: Vec<u8>) -> Result<E2eeDecrypted> {
        let d = m(self.inner.decrypt(group_id, ciphertext))?;
        Ok(E2eeDecrypted {
            plaintext: d.plaintext,
            sender_user_id: d.sender_user_id,
            sender_leaf_index: d.sender_leaf_index,
            epoch: n(d.epoch),
        })
    }

    /// Many messages in one keystore transaction (~40 µs each vs ~90 single).
    pub fn encrypt_batch(&self, group_id: Vec<u8>, items: Vec<E2eeEncryptItem>) -> Result<Vec<E2eeEncrypted>> {
        let items = items
            .into_iter()
            .map(|i| mh_crypto::engine::EncryptItem { plaintext: i.plaintext, history_message_id: i.history_message_id })
            .collect();
        let out = m(self.inner.encrypt_batch(group_id, items))?;
        Ok(out
            .into_iter()
            .map(|o| E2eeEncrypted { ciphertext: o.ciphertext, epoch: n(o.epoch), history_ciphertext: o.history_ciphertext })
            .collect())
    }

    /// Many ciphertexts in one keystore transaction, one result each, in order.
    /// Use for a delivery or a page of previews (decrypt once per message id).
    pub fn decrypt_batch(&self, group_id: Vec<u8>, ciphertexts: Vec<Vec<u8>>) -> Result<Vec<E2eeDecryptResult>> {
        let out = m(self.inner.decrypt_batch(group_id, ciphertexts))?;
        Ok(out
            .into_iter()
            .map(|r| match r {
                Ok(d) => E2eeDecryptResult {
                    ok: Some(E2eeDecrypted {
                        plaintext: d.plaintext,
                        sender_user_id: d.sender_user_id,
                        sender_leaf_index: d.sender_leaf_index,
                        epoch: n(d.epoch),
                    }),
                    error: None,
                },
                Err(e) => E2eeDecryptResult { ok: None, error: Some(e) },
            })
            .collect())
    }

    pub fn export_history_key(&self, group_id: Vec<u8>) -> Result<E2eeHistoryKey> {
        let k = m(self.inner.export_history_key(group_id))?;
        Ok(E2eeHistoryKey { epoch: n(k.epoch), key: k.key })
    }
}

// ---- free functions: identity -------------------------------------------------------------

pub fn e2ee_ask_generate() -> E2eeKeyPair {
    keypair(identity::ask_generate())
}

pub fn e2ee_ask_import(secret: Vec<u8>) -> Result<E2eeKeyPair> {
    Ok(keypair(m(identity::ask_import(secret))?))
}

pub fn e2ee_history_seal(history_key: Vec<u8>, message_id: String, plaintext: Vec<u8>) -> Result<Vec<u8>> {
    m(eng::history_seal(history_key, message_id, plaintext))
}

pub fn e2ee_history_open(history_key: Vec<u8>, message_id: String, sealed: Vec<u8>) -> Result<Vec<u8>> {
    m(eng::history_open(history_key, message_id, sealed))
}

// ---- free functions: media ----------------------------------------------------------------

pub fn e2ee_media_generate_key() -> Vec<u8> {
    media::media_generate_key()
}

pub fn e2ee_media_layout(plain_len: i64) -> Result<E2eeMediaLayout> {
    let l = media::media_layout(u(plain_len, "plain_len")?);
    Ok(E2eeMediaLayout {
        plain_len: n(l.plain_len),
        padded_len: n(l.padded_len),
        segments: n(l.segments),
        cipher_len: n(l.cipher_len),
        header_len: l.header_len,
        full_segment_cipher_len: l.full_segment_cipher_len,
    })
}

/// Byte range [start, end) of segment `index` inside the stored blob.
pub fn e2ee_media_segment_range(plain_len: i64, index: i64) -> Result<Vec<i64>> {
    let (s, e) = m(media::media_segment_range(u(plain_len, "plain_len")?, u(index, "index")?))?;
    Ok(vec![n(s), n(e)])
}

/// First and last segment (inclusive) covering the plaintext byte range [from, to).
pub fn e2ee_media_segments_for_plain_range(plain_len: i64, from: i64, to: i64) -> Result<Vec<i64>> {
    let (a, b) = m(media::media_segments_for_plain_range(u(plain_len, "plain_len")?, u(from, "from")?, u(to, "to")?))?;
    Ok(vec![n(a), n(b)])
}

pub fn e2ee_media_encrypt(key: Vec<u8>, plaintext: Vec<u8>) -> Result<E2eeMediaEncrypted> {
    let (blob, i) = m(media::media_encrypt(key, plaintext))?;
    Ok(E2eeMediaEncrypted {
        blob,
        info: E2eeMediaInfo {
            plain_len: n(i.plain_len),
            padded_len: n(i.padded_len),
            cipher_len: n(i.cipher_len),
            cipher_sha256: i.cipher_sha256,
        },
    })
}

pub fn e2ee_media_decrypt(key: Vec<u8>, plain_len: i64, blob: Vec<u8>) -> Result<Vec<u8>> {
    m(media::media_decrypt(key, u(plain_len, "plain_len")?, blob))
}

/// `header` is the first 8 bytes of the blob. Padme zeros are kept on the last segment.
pub fn e2ee_media_decrypt_segment(key: Vec<u8>, header: Vec<u8>, index: i64, is_last: bool, segment_ct: Vec<u8>) -> Result<Vec<u8>> {
    m(media::media_decrypt_segment(key, header, u(index, "index")?, is_last, segment_ct))
}

pub fn e2ee_media_decrypt_segment_trimmed(key: Vec<u8>, header: Vec<u8>, plain_len: i64, index: i64, segment_ct: Vec<u8>) -> Result<Vec<u8>> {
    m(media::media_decrypt_segment_trimmed(key, header, u(plain_len, "plain_len")?, u(index, "index")?, segment_ct))
}

pub fn e2ee_media_sha256(data: Vec<u8>) -> Vec<u8> {
    media::media_sha256(data)
}

// ---- free functions: push (NSE / PushKit / FCM service open envelopes with the same code) --

pub fn e2ee_push_open(push_key: Vec<u8>, envelope: String) -> Result<Vec<u8>> {
    m(push::push_open(push_key, envelope))
}

pub fn e2ee_push_thread_id(push_key: Vec<u8>, room_id: String) -> String {
    push::push_thread_id(push_key, room_id)
}

pub fn e2ee_push_collapse_id(push_key: Vec<u8>, id: String) -> String {
    push::push_collapse_id(push_key, id)
}

// ---- free functions: frank (message franking) ---------------------------------------------

pub fn e2ee_frank(frank_key: Vec<u8>, plaintext: Vec<u8>, room_id: String, sender_id: String, message_id: String) -> Vec<u8> {
    frank::frank(frank_key, plaintext, room_id, sender_id, message_id)
}

pub fn e2ee_frank_verify(frank_key: Vec<u8>, plaintext: Vec<u8>, room_id: String, sender_id: String, message_id: String, tag: Vec<u8>) -> bool {
    frank::frank_verify(frank_key, plaintext, room_id, sender_id, message_id, tag)
}

// ---- free functions: archive / recovery keys ----------------------------------------------

pub fn e2ee_archive_derive_wrap_key(phrase: String) -> Vec<u8> {
    archive::derive_wrap_key(phrase)
}

pub fn e2ee_archive_generate_key() -> Vec<u8> {
    archive::generate_archive_key()
}

pub fn e2ee_archive_personal_data_key(archive_key: Vec<u8>) -> Vec<u8> {
    archive::personal_data_key(archive_key)
}

pub fn e2ee_archive_wrap_key(wrap_key: Vec<u8>, archive_key: Vec<u8>) -> Result<Vec<u8>> {
    m(archive::wrap_archive_key(wrap_key, archive_key))
}

pub fn e2ee_archive_unwrap_key(wrap_key: Vec<u8>, wrapped: Vec<u8>) -> Result<Vec<u8>> {
    m(archive::unwrap_archive_key(wrap_key, wrapped))
}

pub fn e2ee_archive_wrap_ask(wrap_key: Vec<u8>, ask_secret: Vec<u8>) -> Result<Vec<u8>> {
    m(archive::wrap_ask(wrap_key, ask_secret))
}

pub fn e2ee_archive_unwrap_ask(wrap_key: Vec<u8>, wrapped: Vec<u8>) -> Result<Vec<u8>> {
    m(archive::unwrap_ask(wrap_key, wrapped))
}

pub fn e2ee_archive_wrap_history_key(archive_key: Vec<u8>, group_id: Vec<u8>, epoch: i64, history_key: Vec<u8>) -> Result<Vec<u8>> {
    m(archive::wrap_history_key(archive_key, group_id, u(epoch, "epoch")?, history_key))
}

pub fn e2ee_archive_unwrap_history_key(archive_key: Vec<u8>, group_id: Vec<u8>, epoch: i64, wrapped: Vec<u8>) -> Result<Vec<u8>> {
    m(archive::unwrap_history_key(archive_key, group_id, u(epoch, "epoch")?, wrapped))
}
