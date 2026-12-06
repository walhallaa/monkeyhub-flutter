//! MLS engine over the SQLite keystore. Every public method is one BEGIN IMMEDIATE transaction
//! that reloads group state from the store first, so the app and a notification extension
//! (two processes, one DB file) can never act on stale state.

use crate::identity::*;
use crate::kvstore::SqlStorage;
use crate::suite::*;
use crate::util::*;
use openmls::prelude::tls_codec::{Deserialize as TlsDeserialize, Serialize as TlsSerialize};
use openmls::prelude::*;
use openmls_basic_credential::SignatureKeyPair;
use openmls_rust_crypto::RustCrypto;
use openmls_traits::OpenMlsProvider;
use rusqlite::{params, Connection, OptionalExtension};
use std::collections::HashMap;
use std::sync::Mutex;

pub struct MhProvider {
    crypto: RustCrypto,
    storage: SqlStorage,
}

impl OpenMlsProvider for MhProvider {
    type CryptoProvider = RustCrypto;
    type RandProvider = RustCrypto;
    type StorageProvider = SqlStorage;
    fn storage(&self) -> &Self::StorageProvider {
        &self.storage
    }
    fn crypto(&self) -> &Self::CryptoProvider {
        &self.crypto
    }
    fn rand(&self) -> &Self::RandProvider {
        &self.crypto
    }
}

#[derive(Clone, Debug)]
pub struct DeviceKeys {
    pub sig_pub: Vec<u8>,
    pub hpke_pub: Vec<u8>,
}

#[derive(Clone, Debug)]
pub struct KeyPackageOut {
    pub key_package: Vec<u8>,
    pub hash_ref: Vec<u8>,
    pub last_resort: bool,
}

#[derive(Clone, Debug)]
pub struct MemberInfo {
    pub leaf_index: u32,
    pub user_id: String,
    pub device_sig_pub: Vec<u8>,
    pub device_hpke_pub: Vec<u8>,
    pub is_self: bool,
}

/// A commit we created. It is PENDING until the server accepted it (one writer per epoch):
/// call `merge_pending_commit` on acceptance, `discard_pending_commit` on rejection.
#[derive(Clone, Debug)]
pub struct CommitOut {
    pub commit: Vec<u8>,
    pub welcome: Option<Vec<u8>>,
    pub epoch_before: u64,
    /// Serialized GroupInfo (ratchet tree + external pub) for the epoch this PENDING commit creates, the
    /// one the server stores for external joins. Lets the caller post commit + GroupInfo first and merge
    /// only on acceptance (or discard on rejection). `None` only if the group config has no ratchet tree.
    pub group_info: Option<Vec<u8>>,
}

fn gi_bytes(gi: Option<openmls::messages::group_info::GroupInfo>) -> Res<Option<Vec<u8>>> {
    gi.map(|g| MlsMessageOut::from(g).tls_serialize_detached()).transpose().map_err(e("ser"))
}

#[derive(Clone, Debug)]
pub struct JoinOut {
    pub group_id: Vec<u8>,
    pub epoch: u64,
    pub members: Vec<MemberInfo>,
}

#[derive(Clone, Debug)]
pub struct EncryptOut {
    pub ciphertext: Vec<u8>,
    pub epoch: u64,
    /// Optional sidecar for history catch-up (see README "History"), present when requested.
    pub history_ciphertext: Option<Vec<u8>>,
}

#[derive(Clone, Debug)]
pub struct Decrypted {
    pub plaintext: Vec<u8>,
    pub sender_user_id: String,
    pub sender_leaf_index: u32,
    pub epoch: u64,
}

#[derive(Clone, Debug)]
pub struct CommitApplied {
    pub new_epoch: u64,
    pub added: Vec<MemberInfo>,
    pub removed: Vec<MemberInfo>,
    /// True if this commit removed our own leaf (the group is no longer active for us).
    pub self_removed: bool,
}

#[derive(Clone, Debug)]
pub struct HistoryKey {
    pub epoch: u64,
    pub key: Vec<u8>,
}

/// Hot-path cache: loaded groups and the signing material, valid only while SQLite's
/// `data_version` (bumped when ANOTHER connection/process commits) is unchanged. Any non-hot
/// operation clears it, so a cached group is always identical to what is in the store.
struct Cache {
    dv: i64,
    groups: HashMap<Vec<u8>, MlsGroup>,
    signer: Option<(Vec<u8>, Vec<u8>, Vec<u8>)>, // (sig sk, sig pk, credential)
}

pub struct MlsEngine {
    p: MhProvider,
    op: Mutex<()>,
    cache: Mutex<Cache>,
}

/// One plaintext for `encrypt_batch`.
#[derive(Clone, Debug)]
pub struct EncryptItem {
    pub plaintext: Vec<u8>,
    pub history_message_id: Option<String>,
}

const MAX_PAST_EPOCHS: usize = 10;
const KP_LIFETIME_DAYS: u64 = 90;
const LAST_RESORT_DAYS: u64 = 3650;

fn gid(b: &[u8]) -> GroupId {
    GroupId::from_slice(b)
}

fn join_config() -> MlsGroupJoinConfig {
    MlsGroupJoinConfig::builder()
        .use_ratchet_tree_extension(true)
        .max_past_epochs(MAX_PAST_EPOCHS)
        // Offline devices fetch backlogs out of order; be generous (secret tree keeps skipped keys).
        .sender_ratchet_configuration(SenderRatchetConfiguration::new(1000, 10_000))
        .build()
}

fn create_config(suite: Ciphersuite) -> MlsGroupCreateConfig {
    MlsGroupCreateConfig::builder()
        .ciphersuite(suite)
        .use_ratchet_tree_extension(true)
        .max_past_epochs(MAX_PAST_EPOCHS)
        .sender_ratchet_configuration(SenderRatchetConfiguration::new(1000, 10_000))
        .build()
}

fn e<T: std::fmt::Display>(ctx: &'static str) -> impl FnOnce(T) -> String {
    move |x| format!("{ctx}: {x}")
}

impl MlsEngine {
    pub fn open(path: String, db_key: Vec<u8>) -> Res<MlsEngine> {
        let conn = Connection::open(&path).map_err(e("open"))?;
        Self::from_conn(conn, db_key)
    }

    pub fn open_in_memory(db_key: Vec<u8>) -> Res<MlsEngine> {
        Self::from_conn(Connection::open_in_memory().map_err(e("open"))?, db_key)
    }

    fn from_conn(conn: Connection, db_key: Vec<u8>) -> Res<MlsEngine> {
        conn.busy_timeout(std::time::Duration::from_secs(10)).map_err(e("busy_timeout"))?;
        // WAL is a no-op for :memory:; ignore the returned mode.
        let _: String = conn.query_row("PRAGMA journal_mode=WAL", [], |r| r.get(0)).map_err(e("wal"))?;
        conn.execute_batch(
            "PRAGMA synchronous=NORMAL;
             CREATE TABLE IF NOT EXISTS mh_groups (h BLOB PRIMARY KEY, v BLOB NOT NULL) WITHOUT ROWID;
             CREATE TABLE IF NOT EXISTS mh_meta (h BLOB PRIMARY KEY, v BLOB NOT NULL) WITHOUT ROWID;",
        )
        .map_err(e("schema"))?;
        let storage = SqlStorage::new(conn, &db_key)?;
        Ok(MlsEngine {
            p: MhProvider { crypto: RustCrypto::default(), storage },
            op: Mutex::new(()),
            cache: Mutex::new(Cache { dv: -1, groups: HashMap::new(), signer: None }),
        })
    }

    /// One transaction (BEGIN IMMEDIATE = cross-process write lock; ops take microseconds).
    fn tx<T>(&self, f: impl FnOnce(&MhProvider) -> Res<T>) -> Res<T> {
        self.tx_with(false, f)
    }

    /// `hot` operations (encrypt/decrypt) may reuse the in-memory group cache; everything else
    /// clears it first, because it may change group or identity state.
    fn tx_with<T>(&self, hot: bool, f: impl FnOnce(&MhProvider) -> Res<T>) -> Res<T> {
        let _g = self.op.lock().map_err(|_| "engine lock poisoned".to_string())?;
        {
            let conn = self.p.storage.conn.lock().unwrap();
            conn.execute_batch("BEGIN IMMEDIATE").map_err(e("begin"))?;
            // Read under the write lock: nobody can commit between this value and our writes.
            let dv: i64 = conn.query_row("PRAGMA data_version", [], |r| r.get(0)).map_err(e("data_version"))?;
            let mut c = self.cache.lock().unwrap();
            if !hot || c.dv != dv {
                c.groups.clear();
                c.signer = None;
            }
            c.dv = dv;
        }
        let r = f(&self.p);
        if r.is_ok() {
            self.p.storage.flush();
        } else {
            self.p.storage.discard();
        }
        let storage_err = self.p.storage.take_error();
        let conn = self.p.storage.conn.lock().unwrap();
        match (r, storage_err) {
            (Ok(v), None) => {
                conn.execute_batch("COMMIT").map_err(e("commit"))?;
                Ok(v)
            }
            (r, se) => {
                self.p.storage.discard();
                let _ = conn.execute_batch("ROLLBACK");
                match (r, se) {
                    (Err(x), _) => Err(x),
                    (_, Some(s)) => Err(s),
                    _ => unreachable!(),
                }
            }
        }
    }

    // ---- meta (identity material), encrypted with the keystore key --------------------------

    fn meta_put_tx(&self, name: &str, value: &[u8]) -> Res<()> {
        let s = &self.p.storage;
        let h = s.row_key(format!("meta/{name}").as_bytes());
        let blob = s.seal(&h, value)?;
        s.conn
            .lock()
            .unwrap()
            .execute("INSERT OR REPLACE INTO mh_meta (h, v) VALUES (?1, ?2)", params![&h[..], blob])
            .map_err(e("meta write"))?;
        Ok(())
    }

    fn meta_get_raw(&self, name: &str) -> Res<Option<Vec<u8>>> {
        let s = &self.p.storage;
        let h = s.row_key(format!("meta/{name}").as_bytes());
        let blob: Option<Vec<u8>> = s
            .conn
            .lock()
            .unwrap()
            .query_row("SELECT v FROM mh_meta WHERE h = ?1", params![&h[..]], |r| r.get(0))
            .optional()
            .map_err(e("meta read"))?;
        blob.map(|b| s.open(&h, &b)).transpose()
    }

    pub fn meta_put(&self, name: String, value: Vec<u8>) -> Res<()> {
        self.tx(|_| self.meta_put_tx(&name, &value))
    }
    pub fn meta_get(&self, name: String) -> Res<Option<Vec<u8>>> {
        self.meta_get_raw(&name)
    }

    // ---- identity ---------------------------------------------------------------------------

    /// Generates the device MLS signature key and HPKE keypair if absent (idempotent).
    pub fn ensure_device_keys(&self) -> Res<DeviceKeys> {
        self.tx(|_| {
            if self.meta_get_raw("dev_sig_sk")?.is_none() {
                let sig = device_sig_generate();
                let hp = device_hpke_generate()?;
                self.meta_put_tx("dev_sig_sk", &sig.secret)?;
                self.meta_put_tx("dev_sig_pk", &sig.public)?;
                self.meta_put_tx("dev_hpke_sk", &hp.secret)?;
                self.meta_put_tx("dev_hpke_pk", &hp.public)?;
            }
            self.device_keys_inner()
        })
    }

    fn device_keys_inner(&self) -> Res<DeviceKeys> {
        Ok(DeviceKeys {
            sig_pub: self.meta_get_raw("dev_sig_pk")?.ok_or("device keys not generated")?,
            hpke_pub: self.meta_get_raw("dev_hpke_pk")?.ok_or("device keys not generated")?,
        })
    }

    pub fn device_keys(&self) -> Res<DeviceKeys> {
        self.device_keys_inner()
    }

    /// Stores the ASK on this device (first device, or after linking / recovery).
    pub fn set_ask(&self, ask_secret: Vec<u8>) -> Res<Vec<u8>> {
        let kp = ask_import(ask_secret)?;
        self.tx(|_| self.meta_put_tx("ask_sk", &kp.secret))?;
        Ok(kp.public)
    }
    pub fn export_ask(&self) -> Res<Option<Vec<u8>>> {
        self.meta_get_raw("ask_sk")
    }

    /// Signs a credential for ANOTHER device (device link): needs the ASK on this device.
    pub fn sign_credential_for_device(&self, user_id: String, device_sig_pub: Vec<u8>, device_hpke_pub: Vec<u8>, created_at: i64) -> Res<Vec<u8>> {
        let ask = self.meta_get_raw("ask_sk")?.ok_or("this device does not hold the ASK")?;
        sign_device_credential(ask, user_id, device_sig_pub, device_hpke_pub, created_at)
    }

    /// First device ever: signs and installs this device's own credential with the stored ASK.
    pub fn issue_own_credential(&self, user_id: String, created_at: i64) -> Res<Vec<u8>> {
        let k = self.ensure_device_keys()?;
        let c = self.sign_credential_for_device(user_id, k.sig_pub, k.hpke_pub, created_at)?;
        let ask_pub = ask_import(self.export_ask()?.ok_or("no ASK")?)?.public;
        self.install_credential(c.clone(), ask_pub)?;
        Ok(c)
    }

    /// Installs the ASK-signed credential for this device after verifying it chains to `ask_pub`
    /// and names exactly this device's keys.
    pub fn install_credential(&self, credential: Vec<u8>, ask_pub: Vec<u8>) -> Res<()> {
        let dk = self.device_keys_inner()?;
        let c = verify_device_credential(ask_pub, credential.clone())?;
        if c.device_sig_pub != dk.sig_pub || c.device_hpke_pub != dk.hpke_pub {
            return Err("credential does not name this device's keys".into());
        }
        self.tx(|_| self.meta_put_tx("dev_cred", &credential))
    }

    pub fn own_credential(&self) -> Res<Option<Vec<u8>>> {
        self.meta_get_raw("dev_cred")
    }

    /// Seals a call signal from this device (uses the stored device key and credential).
    pub fn seal_signal(&self, target_hpke_pub: Vec<u8>, plaintext: Vec<u8>, aad: Vec<u8>) -> Res<Vec<u8>> {
        let sk = self.meta_get_raw("dev_sig_sk")?.ok_or("device keys not generated")?;
        let cred = self.meta_get_raw("dev_cred")?.ok_or("no device credential installed")?;
        crate::signal::seal_signal(target_hpke_pub, sk, cred, plaintext, aad)
    }

    /// Opens a call signal addressed to this device.
    pub fn open_signal(&self, sealed: Vec<u8>, aad: Vec<u8>, pins: Vec<PinnedAsk>) -> Res<crate::signal::OpenedSignal> {
        let sk = self.meta_get_raw("dev_hpke_sk")?.ok_or("device keys not generated")?;
        let pk = self.meta_get_raw("dev_hpke_pk")?.ok_or("device keys not generated")?;
        crate::signal::open_signal(sk, pk, sealed, aad, pins)
    }

    fn signer_cached(&self) -> Res<(SignatureKeyPair, CredentialWithKey, Vec<u8>)> {
        let cached = self.cache.lock().unwrap().signer.clone();
        let (sk, pk, cred) = match cached {
            Some(t) => t,
            None => {
                let sk = self.meta_get_raw("dev_sig_sk")?.ok_or("device keys not generated")?;
                let pk = self.meta_get_raw("dev_sig_pk")?.ok_or("device keys not generated")?;
                let cred = self.meta_get_raw("dev_cred")?.ok_or("no device credential installed")?;
                self.cache.lock().unwrap().signer = Some((sk.clone(), pk.clone(), cred.clone()));
                (sk, pk, cred)
            }
        };
        Ok(Self::build_signer(sk, pk, cred))
    }

    fn take_group(&self, p: &MhProvider, id: &[u8]) -> Res<MlsGroup> {
        match self.cache.lock().unwrap().groups.remove(id) {
            Some(g) => Ok(g),
            None => self.load(p, id),
        }
    }

    fn put_group(&self, id: &[u8], g: MlsGroup) {
        self.cache.lock().unwrap().groups.insert(id.to_vec(), g);
    }

    fn signer(&self) -> Res<(SignatureKeyPair, CredentialWithKey, Vec<u8>)> {
        let sk = self.meta_get_raw("dev_sig_sk")?.ok_or("device keys not generated")?;
        let pk = self.meta_get_raw("dev_sig_pk")?.ok_or("device keys not generated")?;
        let cred = self.meta_get_raw("dev_cred")?.ok_or("no device credential installed")?;
        Ok(Self::build_signer(sk, pk, cred))
    }

    fn build_signer(sk: Vec<u8>, pk: Vec<u8>, cred: Vec<u8>) -> (SignatureKeyPair, CredentialWithKey, Vec<u8>) {
        let signer = SignatureKeyPair::from_raw(SignatureScheme::ED25519, sk, pk.clone());
        let cwk = CredentialWithKey { credential: BasicCredential::new(cred.clone()).into(), signature_key: pk.into() };
        (signer, cwk, cred)
    }

    // ---- credential verification ------------------------------------------------------------

    fn verify_leaf(pins: &[PinnedAsk], cred: &Credential, sig_key: &[u8]) -> Res<DeviceCredential> {
        let basic = BasicCredential::try_from(cred.clone()).map_err(|_| "leaf credential is not basic".to_string())?;
        let dc = verify_with_pins(pins, basic.identity())?;
        if dc.device_sig_pub != sig_key {
            return Err("leaf signature key does not match its credential".into());
        }
        Ok(dc)
    }

    fn member_info(m: &Member, own: LeafNodeIndex) -> Res<MemberInfo> {
        let basic = BasicCredential::try_from(m.credential.clone()).map_err(|_| "leaf credential is not basic".to_string())?;
        let dc = parse_device_credential(basic.identity())?;
        Ok(MemberInfo {
            leaf_index: m.index.u32(),
            user_id: dc.user_id,
            device_sig_pub: dc.device_sig_pub,
            device_hpke_pub: dc.device_hpke_pub,
            is_self: m.index == own,
        })
    }

    fn members_of(group: &MlsGroup) -> Res<Vec<MemberInfo>> {
        let own = group.own_leaf_index();
        group.members().map(|m| Self::member_info(&m, own)).collect()
    }

    fn verify_group_members(group: &MlsGroup, pins: &[PinnedAsk]) -> Res<()> {
        for m in group.members() {
            Self::verify_leaf(pins, &m.credential, m.signature_key.as_slice())?;
        }
        Ok(())
    }

    // ---- key packages -----------------------------------------------------------------------

    fn make_kp(&self, p: &MhProvider, suite: u16, last_resort: bool) -> Res<KeyPackageOut> {
        let (signer, cwk, _) = self.signer()?;
        let days = if last_resort { LAST_RESORT_DAYS } else { KP_LIFETIME_DAYS };
        let mut b = KeyPackage::builder().key_package_lifetime(Lifetime::new(days * 24 * 3600));
        if last_resort {
            b = b
                .mark_as_last_resort()
                .leaf_node_capabilities(Capabilities::builder().extensions(vec![ExtensionType::LastResort]).build());
        }
        let bundle = b.build(to_suite(suite)?, p, &signer, cwk).map_err(e("key package"))?;
        let kp = bundle.key_package();
        Ok(KeyPackageOut {
            key_package: kp.tls_serialize_detached().map_err(e("kp serialize"))?,
            hash_ref: kp.hash_ref(p.crypto()).map_err(e("kp ref"))?.as_slice().to_vec(),
            last_resort,
        })
    }

    /// `count` regular key packages (single use) for `suite`.
    pub fn generate_key_packages(&self, count: u32, suite: u16) -> Res<Vec<KeyPackageOut>> {
        self.tx(|p| (0..count).map(|_| self.make_kp(p, suite, false)).collect())
    }

    /// A last-resort key package (reusable fallback; the server hands it out only when the
    /// regular ones are exhausted).
    pub fn generate_last_resort_key_package(&self, suite: u16) -> Res<KeyPackageOut> {
        self.tx(|p| self.make_kp(p, suite, true))
    }

    fn parse_kp(&self, p: &MhProvider, bytes: &[u8], pins: &[PinnedAsk]) -> Res<KeyPackage> {
        let kpi = KeyPackageIn::tls_deserialize_exact(bytes).map_err(e("kp parse"))?;
        let kp = kpi.validate(p.crypto(), ProtocolVersion::Mls10).map_err(e("kp validate"))?;
        Self::verify_leaf(pins, kp.leaf_node().credential(), kp.leaf_node().signature_key().as_slice())?;
        Ok(kp)
    }

    // ---- groups -----------------------------------------------------------------------------

    fn index_group(&self, id: &[u8]) -> Res<()> {
        let s = &self.p.storage;
        let h = s.row_key(format!("group/{}", id.len()).as_bytes().iter().chain(id).copied().collect::<Vec<u8>>().as_slice());
        let blob = s.seal(&h, id)?;
        s.conn.lock().unwrap().execute("INSERT OR REPLACE INTO mh_groups (h, v) VALUES (?1, ?2)", params![&h[..], blob]).map_err(e("index"))?;
        Ok(())
    }

    fn unindex_group(&self, id: &[u8]) -> Res<()> {
        let s = &self.p.storage;
        let h = s.row_key(format!("group/{}", id.len()).as_bytes().iter().chain(id).copied().collect::<Vec<u8>>().as_slice());
        s.conn.lock().unwrap().execute("DELETE FROM mh_groups WHERE h = ?1", params![&h[..]]).map_err(e("unindex"))?;
        Ok(())
    }

    pub fn list_groups(&self) -> Res<Vec<Vec<u8>>> {
        let s = &self.p.storage;
        let rows: Vec<(Vec<u8>, Vec<u8>)> = {
            let c = s.conn.lock().unwrap();
            let mut st = c.prepare("SELECT h, v FROM mh_groups").map_err(e("list"))?;
            let it = st.query_map([], |r| Ok((r.get(0)?, r.get(1)?))).map_err(e("list"))?;
            it.collect::<Result<_, _>>().map_err(e("list"))?
        };
        rows.into_iter().map(|(h, v)| s.open(&h, &v)).collect()
    }

    fn load(&self, p: &MhProvider, id: &[u8]) -> Res<MlsGroup> {
        MlsGroup::load(p.storage(), &gid(id)).map_err(e("load group"))?.ok_or_else(|| "no such group".to_string())
    }

    pub fn group_exists(&self, group_id: Vec<u8>) -> Res<bool> {
        self.tx(|p| Ok(MlsGroup::load(p.storage(), &gid(&group_id)).map_err(e("load group"))?.is_some()))
    }

    pub fn group_epoch(&self, group_id: Vec<u8>) -> Res<u64> {
        self.tx(|p| Ok(self.load(p, &group_id)?.epoch().as_u64()))
    }

    pub fn group_members(&self, group_id: Vec<u8>) -> Res<Vec<MemberInfo>> {
        self.tx(|p| Self::members_of(&self.load(p, &group_id)?))
    }

    pub fn create_group(&self, group_id: Vec<u8>, suite: u16) -> Res<()> {
        self.tx(|p| {
            let (signer, cwk, _) = self.signer()?;
            let cfg = create_config(to_suite(suite)?);
            MlsGroup::new_with_group_id(p, &signer, &cfg, gid(&group_id), cwk).map_err(e("create group"))?;
            self.index_group(&group_id)
        })
    }

    pub fn delete_group(&self, group_id: Vec<u8>) -> Res<()> {
        self.tx(|p| {
            if let Some(mut g) = MlsGroup::load(p.storage(), &gid(&group_id)).map_err(e("load group"))? {
                g.delete(p.storage()).map_err(e("delete group"))?;
            }
            self.unindex_group(&group_id)
        })
    }

    /// Adds devices from their key packages. Credentials are verified against `pins` first; a
    /// missing pin errors with "unknown ASK for user X" (fetch it, retry). The commit is pending.
    pub fn add_members(&self, group_id: Vec<u8>, key_packages: Vec<Vec<u8>>, pins: Vec<PinnedAsk>) -> Res<CommitOut> {
        self.tx(|p| {
            let (signer, _, _) = self.signer()?;
            let mut g = self.load(p, &group_id)?;
            let kps = key_packages.iter().map(|b| self.parse_kp(p, b, &pins)).collect::<Res<Vec<_>>>()?;
            let before = g.epoch().as_u64();
            let (commit, welcome, gi) = g.add_members(p, &signer, &kps).map_err(e("add members"))?;
            Ok(CommitOut {
                commit: commit.tls_serialize_detached().map_err(e("ser"))?,
                welcome: Some(welcome.tls_serialize_detached().map_err(e("ser"))?),
                epoch_before: before,
                group_info: gi_bytes(gi)?,
            })
        })
    }

    pub fn remove_members(&self, group_id: Vec<u8>, leaf_indices: Vec<u32>) -> Res<CommitOut> {
        self.tx(|p| {
            let (signer, _, _) = self.signer()?;
            let mut g = self.load(p, &group_id)?;
            let idx: Vec<LeafNodeIndex> = leaf_indices.iter().map(|i| LeafNodeIndex::new(*i)).collect();
            let before = g.epoch().as_u64();
            let (commit, welcome, gi) = g.remove_members(p, &signer, &idx).map_err(e("remove members"))?;
            Ok(CommitOut {
                commit: commit.tls_serialize_detached().map_err(e("ser"))?,
                welcome: welcome.map(|w| w.tls_serialize_detached()).transpose().map_err(e("ser"))?,
                epoch_before: before,
                group_info: gi_bytes(gi)?,
            })
        })
    }

    /// ONE commit that removes `leaf_indices` and adds `key_packages` (either list may be empty, not
    /// both). Group maintenance: drop revoked devices and add new ones in a single epoch step. Removals
    /// apply before adds, so an add can take a freed leaf index. The commit is pending.
    pub fn change_members(&self, group_id: Vec<u8>, leaf_indices: Vec<u32>, key_packages: Vec<Vec<u8>>, pins: Vec<PinnedAsk>) -> Res<CommitOut> {
        if leaf_indices.is_empty() && key_packages.is_empty() {
            return Err("nothing to change".into());
        }
        self.tx(|p| {
            let (signer, _, _) = self.signer()?;
            let mut g = self.load(p, &group_id)?;
            let kps = key_packages.iter().map(|b| self.parse_kp(p, b, &pins)).collect::<Res<Vec<_>>>()?;
            let idx: Vec<LeafNodeIndex> = leaf_indices.iter().map(|i| LeafNodeIndex::new(*i)).collect();
            let before = g.epoch().as_u64();
            let bundle = g
                .commit_builder()
                .propose_removals(idx)
                .propose_adds(kps)
                .load_psks(p.storage())
                .map_err(e("change members"))?
                .build(p.rand(), p.crypto(), &signer, |_| true)
                .map_err(e("change members"))?
                .stage_commit(p)
                .map_err(e("change members"))?;
            let welcome = bundle.to_welcome_msg().map(|w| w.tls_serialize_detached()).transpose().map_err(e("ser"))?;
            let (commit, _, gi) = bundle.into_contents();
            Ok(CommitOut {
                commit: commit.tls_serialize_detached().map_err(e("ser"))?,
                welcome,
                epoch_before: before,
                group_info: gi_bytes(gi)?,
            })
        })
    }

    /// Post-compromise-security update of our own leaf.
    pub fn self_update(&self, group_id: Vec<u8>) -> Res<CommitOut> {
        self.tx(|p| {
            let (signer, _, _) = self.signer()?;
            let mut g = self.load(p, &group_id)?;
            let before = g.epoch().as_u64();
            let b = g.self_update(p, &signer, LeafNodeParameters::default()).map_err(e("self update"))?;
            let (commit, welcome, gi) = b.into_contents();
            Ok(CommitOut {
                commit: commit.tls_serialize_detached().map_err(e("ser"))?,
                welcome: welcome.map(|w| w.tls_serialize_detached()).transpose().map_err(e("ser"))?,
                epoch_before: before,
                group_info: gi_bytes(gi)?,
            })
        })
    }

    pub fn merge_pending_commit(&self, group_id: Vec<u8>) -> Res<u64> {
        self.tx(|p| {
            let mut g = self.load(p, &group_id)?;
            g.merge_pending_commit(p).map_err(e("merge pending commit"))?;
            Ok(g.epoch().as_u64())
        })
    }

    /// The server rejected our commit (stale epoch): drop it; fetch commits, then redo.
    pub fn discard_pending_commit(&self, group_id: Vec<u8>) -> Res<()> {
        self.tx(|p| {
            let mut g = self.load(p, &group_id)?;
            g.clear_pending_commit(p.storage()).map_err(e("clear pending commit"))
        })
    }

    /// GroupInfo (with ratchet tree) for the CURRENT epoch; the server stores it for external joins.
    pub fn export_group_info(&self, group_id: Vec<u8>) -> Res<Vec<u8>> {
        self.tx(|p| {
            let (signer, _, _) = self.signer()?;
            let g = self.load(p, &group_id)?;
            g.export_group_info(p.crypto(), &signer, true).map_err(e("export group info"))?.tls_serialize_detached().map_err(e("ser"))
        })
    }

    /// Joins from a Welcome. Verifies every member's credential against `pins` BEFORE
    /// persisting anything (error = nothing stored).
    pub fn process_welcome(&self, welcome: Vec<u8>, pins: Vec<PinnedAsk>) -> Res<JoinOut> {
        self.tx(|p| {
            let msg = MlsMessageIn::tls_deserialize_exact(welcome.as_slice()).map_err(e("welcome parse"))?;
            let MlsMessageBodyIn::Welcome(w) = msg.extract() else {
                return Err("not a Welcome".into());
            };
            let staged = StagedWelcome::new_from_welcome(p, &join_config(), w, None).map_err(e("welcome"))?;
            for m in staged.members() {
                Self::verify_leaf(&pins, &m.credential, m.signature_key.as_slice())?;
            }
            let g = staged.into_group(p).map_err(e("welcome into group"))?;
            self.index_group(g.group_id().as_slice())?;
            Ok(JoinOut { group_id: g.group_id().as_slice().to_vec(), epoch: g.epoch().as_u64(), members: Self::members_of(&g)? })
        })
    }

    /// External commit join from a stored GroupInfo. Returns the commit to post; it is pending
    /// until `merge_pending_commit`. Members are verified against `pins` now.
    pub fn external_join(&self, group_info: Vec<u8>, pins: Vec<PinnedAsk>) -> Res<(Vec<u8>, CommitOut)> {
        self.tx(|p| {
            let (signer, cwk, _) = self.signer()?;
            let msg = MlsMessageIn::tls_deserialize_exact(group_info.as_slice()).map_err(e("group info parse"))?;
            let MlsMessageBodyIn::GroupInfo(vgi) = msg.extract() else {
                return Err("not a GroupInfo".into());
            };
            #[allow(deprecated)]
            let (g, commit, gi) = MlsGroup::join_by_external_commit(p, &signer, None, vgi, &join_config(), None, None, &[], cwk)
                .map_err(e("external commit"))?;
            Self::verify_group_members(&g, &pins)?;
            self.index_group(g.group_id().as_slice())?;
            let out = CommitOut { commit: commit.tls_serialize_detached().map_err(e("ser"))?, welcome: None, epoch_before: g.epoch().as_u64(), group_info: gi_bytes(gi)? };
            Ok((g.group_id().as_slice().to_vec(), out))
        })
    }

    /// Processes a commit from another member. Credentials of added leaves / the path leaf are
    /// verified against `pins` before the commit is merged (error = state untouched).
    pub fn process_commit(&self, group_id: Vec<u8>, commit: Vec<u8>, pins: Vec<PinnedAsk>) -> Res<CommitApplied> {
        self.tx(|p| {
            let mut g = self.load(p, &group_id)?;
            let own = g.own_leaf_index();
            let before_members = Self::members_of(&g)?;
            let msg = MlsMessageIn::tls_deserialize_exact(commit.as_slice()).map_err(e("commit parse"))?;
            let pm = msg.try_into_protocol_message().map_err(e("not a protocol message"))?;
            let processed = g.process_message(p, pm).map_err(e("process commit"))?;
            let ProcessedMessageContent::StagedCommitMessage(staged) = processed.into_content() else {
                return Err("message is not a commit".into());
            };
            let mut added = Vec::new();
            for ap in staged.add_proposals() {
                let ln = ap.add_proposal().key_package().leaf_node();
                let dc = Self::verify_leaf(&pins, ln.credential(), ln.signature_key().as_slice())?;
                added.push((dc, ln.signature_key().as_slice().to_vec()));
            }
            if let Some(ln) = staged.update_path_leaf_node() {
                Self::verify_leaf(&pins, ln.credential(), ln.signature_key().as_slice())?;
            }
            let removed_idx: Vec<u32> = staged.remove_proposals().map(|r| r.remove_proposal().removed().u32()).collect();
            let self_removed = staged.self_removed();
            g.merge_staged_commit(p, *staged).map_err(e("merge commit"))?;
            let removed = before_members.into_iter().filter(|m| removed_idx.contains(&m.leaf_index)).collect();
            let added_members = Self::members_of(&g).map(|ms| {
                ms.into_iter().filter(|m| added.iter().any(|(_, sk)| *sk == m.device_sig_pub)).collect::<Vec<_>>()
            })?;
            let _ = own;
            Ok(CommitApplied { new_epoch: g.epoch().as_u64(), added: if self_removed { vec![] } else { added_members }, removed, self_removed })
        })
    }

    // ---- application messages ---------------------------------------------------------------

    fn encrypt_one(
        p: &MhProvider,
        g: &mut MlsGroup,
        signer: &SignatureKeyPair,
        group_id: &[u8],
        plaintext: &[u8],
        history_message_id: Option<String>,
    ) -> Res<EncryptOut> {
        let padded = pad_message(plaintext);
        let m = g.create_message(p, signer, &padded).map_err(e("encrypt"))?;
        let history_ciphertext = match history_message_id {
            Some(id) => {
                let hk = g.export_secret(p.crypto(), HISTORY_LABEL, group_id, 32).map_err(e("export"))?;
                Some(history_seal(hk, id, plaintext.to_vec())?)
            }
            None => None,
        };
        Ok(EncryptOut { ciphertext: m.tls_serialize_detached().map_err(e("ser"))?, epoch: g.epoch().as_u64(), history_ciphertext })
    }

    fn decrypt_one(p: &MhProvider, g: &mut MlsGroup, ciphertext: &[u8]) -> Res<Decrypted> {
        let msg = MlsMessageIn::tls_deserialize_exact(ciphertext).map_err(e("ct parse"))?;
        let pm = msg.try_into_protocol_message().map_err(e("not a protocol message"))?;
        let epoch = pm.epoch().as_u64();
        let processed = g.process_message(p, pm).map_err(e("decrypt"))?;
        let sender_idx = match processed.sender() {
            Sender::Member(i) => *i,
            _ => return Err("unexpected sender type".into()),
        };
        let ProcessedMessageContent::ApplicationMessage(app) = processed.into_content() else {
            return Err("message is not an application message (use process_commit)".into());
        };
        let sender = g
            .members()
            .find(|m| m.index == sender_idx)
            .map(|m| Self::member_info(&m, g.own_leaf_index()))
            .transpose()?
            .ok_or("sender leaf not in current tree")?;
        Ok(Decrypted { plaintext: unpad_message(&app.into_bytes())?, sender_user_id: sender.user_id, sender_leaf_index: sender_idx.u32(), epoch })
    }

    /// Pads (Padmé) and encrypts. With `history_message_id` also produces the history sidecar.
    pub fn encrypt(&self, group_id: Vec<u8>, plaintext: Vec<u8>, history_message_id: Option<String>) -> Res<EncryptOut> {
        self.tx_with(true, |p| {
            let (signer, _, _) = self.signer_cached()?;
            let mut g = self.take_group(p, &group_id)?;
            let out = Self::encrypt_one(p, &mut g, &signer, &group_id, &plaintext, history_message_id)?;
            self.put_group(&group_id, g);
            Ok(out)
        })
    }

    /// Encrypts several messages in ONE transaction (all or nothing).
    pub fn encrypt_batch(&self, group_id: Vec<u8>, items: Vec<EncryptItem>) -> Res<Vec<EncryptOut>> {
        self.tx_with(true, |p| {
            let (signer, _, _) = self.signer_cached()?;
            let mut g = self.take_group(p, &group_id)?;
            let mut outs = Vec::with_capacity(items.len());
            for it in items {
                outs.push(Self::encrypt_one(p, &mut g, &signer, &group_id, &it.plaintext, it.history_message_id)?);
            }
            self.put_group(&group_id, g);
            Ok(outs)
        })
    }

    pub fn decrypt(&self, group_id: Vec<u8>, ciphertext: Vec<u8>) -> Res<Decrypted> {
        self.tx_with(true, |p| {
            let mut g = self.take_group(p, &group_id)?;
            let out = Self::decrypt_one(p, &mut g, &ciphertext)?;
            self.put_group(&group_id, g);
            Ok(out)
        })
    }

    /// Notification-extension decrypt (docs/design/e2ee.html 10.2, 24). An MLS message key is
    /// deleted the moment it is used, so the extension's decrypt is THE decryption: in the SAME
    /// transaction the plaintext is parked in the encrypted store as staged entry `nse/e/<n>`
    /// (`n` = previous `nse/seq` + 1), keyed inside the record by sha256(ct). The app imports
    /// entries after its own `nse/cursor` (it alone writes the cursor; the extension alone
    /// appends), so the two processes never write the same key and nothing needs a lock beyond
    /// the transaction. A crash can therefore never leave a consumed key without its plaintext.
    /// Refuses (state untouched) when `max_backlog` entries are already waiting, so a phone that
    /// never opens the app cannot grow the store without bound: the app decrypts those itself.
    ///
    /// Record: sha256(ct)[32] ‖ epoch u64 BE ‖ leaf u32 BE ‖ sender_len u32 BE ‖ sender ‖ plaintext.
    pub fn decrypt_staged(&self, group_id: Vec<u8>, ciphertext: Vec<u8>, max_backlog: u64) -> Res<Decrypted> {
        self.tx_with(true, |p| {
            let seq = self.stage_counter("nse/seq")?;
            let cursor = self.stage_counter("nse/cursor")?;
            if seq.saturating_sub(cursor) >= max_backlog {
                return Err("staged backlog full".into());
            }
            let mut g = self.take_group(p, &group_id)?;
            let out = Self::decrypt_one(p, &mut g, &ciphertext)?;
            let mut rec = Vec::with_capacity(48 + out.sender_user_id.len() + out.plaintext.len());
            rec.extend_from_slice(&sha256(&ciphertext));
            rec.extend_from_slice(&out.epoch.to_be_bytes());
            rec.extend_from_slice(&out.sender_leaf_index.to_be_bytes());
            rec.extend_from_slice(&(out.sender_user_id.len() as u32).to_be_bytes());
            rec.extend_from_slice(out.sender_user_id.as_bytes());
            rec.extend_from_slice(&out.plaintext);
            self.meta_put_tx(&format!("nse/e/{}", seq + 1), &rec)?;
            self.meta_put_tx("nse/seq", &(seq + 1).to_be_bytes())?;
            self.put_group(&group_id, g);
            Ok(out)
        })
    }

    fn stage_counter(&self, name: &str) -> Res<u64> {
        Ok(match self.meta_get_raw(name)? {
            Some(b) if b.len() == 8 => u64::from_be_bytes(b[..8].try_into().unwrap()),
            _ => 0,
        })
    }

    /// Decrypts a backlog in ONE transaction. Each message gets its own result (a replayed or
    /// corrupt message does not affect the others); the group is reloaded from the store after a
    /// failure so a half-applied message can never leak into the next one. Storage errors still
    /// fail the whole call. Results are in input order.
    pub fn decrypt_batch(&self, group_id: Vec<u8>, ciphertexts: Vec<Vec<u8>>) -> Res<Vec<Result<Decrypted, String>>> {
        self.tx_with(true, |p| {
            let mut g = self.take_group(p, &group_id)?;
            let mut outs = Vec::with_capacity(ciphertexts.len());
            for ct in &ciphertexts {
                match Self::decrypt_one(p, &mut g, ct) {
                    Ok(d) => outs.push(Ok(d)),
                    Err(err) => {
                        outs.push(Err(err));
                        g = self.load(p, &group_id)?;
                    }
                }
            }
            self.put_group(&group_id, g);
            Ok(outs)
        })
    }

    // ---- history ----------------------------------------------------------------------------

    /// The epoch history key: MLS exporter("mh-history-v1", groupId, 32). Every member derives
    /// the same key for the epoch; wrap it under AK (archive::wrap_history_key) and upload.
    pub fn export_history_key(&self, group_id: Vec<u8>) -> Res<HistoryKey> {
        self.tx(|p| {
            let g = self.load(p, &group_id)?;
            let key = g.export_secret(p.crypto(), HISTORY_LABEL, &group_id, 32).map_err(e("export"))?;
            Ok(HistoryKey { epoch: g.epoch().as_u64(), key })
        })
    }
}

const HISTORY_LABEL: &str = "mh-history-v1";

fn history_msg_key(history_key: &[u8], message_id: &str) -> [u8; 32] {
    let mut info = b"mh-history-msg-v1:".to_vec();
    info.extend_from_slice(message_id.as_bytes());
    hkdf32(history_key, &info)
}

/// History sidecar: AES-256-GCM(HKDF(epochHistoryKey, messageId), padded plaintext).
pub fn history_seal(history_key: Vec<u8>, message_id: String, plaintext: Vec<u8>) -> Res<Vec<u8>> {
    aead_seal(&history_msg_key(&history_key, &message_id), message_id.as_bytes(), &pad_message(&plaintext))
}

/// Decrypts a history sidecar with NO group state (new device with the epoch's history key).
pub fn history_open(history_key: Vec<u8>, message_id: String, sealed: Vec<u8>) -> Res<Vec<u8>> {
    unpad_message(&aead_open(&history_msg_key(&history_key, &message_id), message_id.as_bytes(), &sealed)?)
}
