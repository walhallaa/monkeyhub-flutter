use mh_crypto::engine::*;
use mh_crypto::identity::*;
use mh_crypto::suite::*;
use std::path::PathBuf;
use std::sync::Arc;

const KEY: [u8; 32] = [9u8; 32];

struct User {
    id: String,
    ask: KeyPair,
}
impl User {
    fn new(id: &str) -> User {
        User { id: id.into(), ask: ask_generate() }
    }
    fn pin(&self) -> PinnedAsk {
        PinnedAsk { user_id: self.id.clone(), ask_pub: self.ask.public.clone() }
    }
}

fn first_device(u: &User, path: Option<PathBuf>) -> MlsEngine {
    let e = match path {
        Some(p) => MlsEngine::open(p.to_string_lossy().into(), KEY.to_vec()).unwrap(),
        None => MlsEngine::open_in_memory(KEY.to_vec()).unwrap(),
    };
    e.ensure_device_keys().unwrap();
    e.set_ask(u.ask.secret.clone()).unwrap();
    e.issue_own_credential(u.id.clone(), 1).unwrap();
    e
}

fn pins(us: &[&User]) -> Vec<PinnedAsk> {
    us.iter().map(|u| u.pin()).collect()
}

fn kp(e: &MlsEngine, suite: u16) -> Vec<u8> {
    e.generate_key_packages(1, suite).unwrap().remove(0).key_package
}

fn flow(suite: u16) {
    let (alice, bob, carol, dave) = (User::new("alice"), User::new("bob"), User::new("carol"), User::new("dave"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, None);
    let c = first_device(&carol, None);
    let all = pins(&[&alice, &bob, &carol, &dave]);
    let g = b"room-1".to_vec();

    a.create_group(g.clone(), suite).unwrap();
    // add bob + carol in one commit
    let out = a.add_members(g.clone(), vec![kp(&b, suite), kp(&c, suite)], all.clone()).unwrap();
    assert_eq!(out.epoch_before, 0);
    assert_eq!(a.merge_pending_commit(g.clone()).unwrap(), 1);
    let w = out.welcome.unwrap();
    let jb = b.process_welcome(w.clone(), all.clone()).unwrap();
    let jc = c.process_welcome(w, all.clone()).unwrap();
    assert_eq!(jb.group_id, g);
    assert_eq!(jb.epoch, 1);
    assert_eq!(jc.members.len(), 3);
    assert!(jb.members.iter().any(|m| m.user_id == "alice" && !m.is_self));

    // messages both ways, with padding hiding length
    let e1 = a.encrypt(g.clone(), b"hello bob and carol".to_vec(), Some("m1".into())).unwrap();
    let d = b.decrypt(g.clone(), e1.ciphertext.clone()).unwrap();
    assert_eq!(d.plaintext, b"hello bob and carol");
    assert_eq!(d.sender_user_id, "alice");
    assert_eq!(c.decrypt(g.clone(), e1.ciphertext.clone()).unwrap().plaintext, b"hello bob and carol");
    // replay of the same ciphertext must fail (forward secrecy: key deleted)
    assert!(b.decrypt(g.clone(), e1.ciphertext).is_err());
    let r = b.encrypt(g.clone(), "selam".as_bytes().to_vec(), None).unwrap();
    assert_eq!(a.decrypt(g.clone(), r.ciphertext).unwrap().plaintext, "selam".as_bytes());

    // history: sidecar opens with only the epoch key, no group state
    let hk = c.export_history_key(g.clone()).unwrap();
    assert_eq!(hk.epoch, 1);
    assert_eq!(hk.key, a.export_history_key(g.clone()).unwrap().key);
    let hs = mh_crypto::engine::history_open(hk.key.clone(), "m1".into(), e1.history_ciphertext.clone().unwrap()).unwrap();
    assert_eq!(hs, b"hello bob and carol");
    assert!(mh_crypto::engine::history_open(hk.key, "m2".into(), e1.history_ciphertext.unwrap()).is_err());

    // self update by bob, applied by alice and carol
    let su = b.self_update(g.clone()).unwrap();
    assert_eq!(b.merge_pending_commit(g.clone()).unwrap(), 2);
    assert_eq!(a.process_commit(g.clone(), su.commit.clone(), all.clone()).unwrap().new_epoch, 2);
    assert_eq!(c.process_commit(g.clone(), su.commit, all.clone()).unwrap().new_epoch, 2);

    // alice removes carol
    let carol_leaf = a.group_members(g.clone()).unwrap().into_iter().find(|m| m.user_id == "carol").unwrap().leaf_index;
    let rm = a.remove_members(g.clone(), vec![carol_leaf]).unwrap();
    a.merge_pending_commit(g.clone()).unwrap();
    let applied = b.process_commit(g.clone(), rm.commit.clone(), all.clone()).unwrap();
    assert_eq!(applied.new_epoch, 3);
    assert_eq!(applied.removed.len(), 1);
    assert_eq!(applied.removed[0].user_id, "carol");
    let ac = c.process_commit(g.clone(), rm.commit, all.clone()).unwrap();
    assert!(ac.self_removed);
    let after = a.encrypt(g.clone(), b"carol must not read this".to_vec(), None).unwrap();
    assert!(c.decrypt(g.clone(), after.ciphertext.clone()).is_err());
    assert_eq!(b.decrypt(g.clone(), after.ciphertext).unwrap().plaintext, b"carol must not read this");

    // dave joins by external commit from the published GroupInfo
    let d_eng = first_device(&dave, None);
    let gi = a.export_group_info(g.clone()).unwrap();
    let (gid, ec) = d_eng.external_join(gi, all.clone()).unwrap();
    assert_eq!(gid, g);
    // server accepts: everyone else processes it, then dave merges
    a.process_commit(g.clone(), ec.commit.clone(), all.clone()).unwrap();
    b.process_commit(g.clone(), ec.commit, all.clone()).unwrap();
    d_eng.merge_pending_commit(g.clone()).unwrap();
    let m = d_eng.encrypt(g.clone(), b"dave here".to_vec(), None).unwrap();
    assert_eq!(a.decrypt(g.clone(), m.ciphertext.clone()).unwrap().plaintext, b"dave here");
    assert_eq!(b.decrypt(g.clone(), m.ciphertext).unwrap().sender_user_id, "dave");
    assert_eq!(d_eng.group_members(g.clone()).unwrap().len(), 3);
    assert_eq!(a.list_groups().unwrap(), vec![g.clone()]);
    a.delete_group(g.clone()).unwrap();
    assert!(!a.group_exists(g).unwrap());
}

#[test]
fn full_flow_classic() {
    flow(SUITE_CLASSIC);
}

#[cfg(feature = "pq")]
#[test]
fn full_flow_pq_hybrid() {
    flow(SUITE_PQ_HYBRID);
}

#[test]
fn default_suite_is_classic_until_pq_draft_is_final() {
    let pq_default = cfg!(feature = "pq") && mh_crypto::suite::PQ_SUITE_FINAL;
    assert_eq!(default_suite(), if pq_default { SUITE_PQ_HYBRID } else { SUITE_CLASSIC });
}

#[test]
fn credential_chain_is_enforced() {
    let (alice, bob, mallory) = (User::new("alice"), User::new("bob"), User::new("mallory"));
    let a = first_device(&alice, None);
    // a "bob" whose credential is signed by mallory's ASK, not bob's
    let fake_bob_user = User { id: "bob".into(), ask: mallory.ask.clone() };
    let fake = first_device(&fake_bob_user, None);
    let g = b"g".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let real_pins = pins(&[&alice, &bob]);
    let err = a.add_members(g.clone(), vec![kp(&fake, SUITE_CLASSIC)], real_pins).unwrap_err();
    assert!(err.contains("chain"), "{err}");
    // no pin for the user at all
    let err = a.add_members(g.clone(), vec![kp(&fake, SUITE_CLASSIC)], vec![]).unwrap_err();
    assert!(err.contains("unknown ASK"), "{err}");
    assert_eq!(a.group_epoch(g).unwrap(), 0, "failed add left the group untouched");
}

#[test]
fn welcome_verification_failure_persists_nothing_then_retry_works() {
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, None);
    let g = b"g".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC)], pins(&[&alice, &bob])).unwrap();
    a.merge_pending_commit(g.clone()).unwrap();
    let w = out.welcome.unwrap();
    let err = b.process_welcome(w.clone(), pins(&[&bob])).unwrap_err();
    assert!(err.contains("unknown ASK for user alice"), "{err}");
    assert!(!b.group_exists(g.clone()).unwrap());
    b.process_welcome(w, pins(&[&alice, &bob])).unwrap();
    assert!(b.group_exists(g).unwrap());
}

#[test]
fn pending_commit_discard_on_server_rejection() {
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, None);
    let g = b"g".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC)], pins(&[&alice, &bob])).unwrap();
    a.discard_pending_commit(g.clone()).unwrap();
    assert_eq!(a.group_epoch(g.clone()).unwrap(), 0);
    // can start a different commit afterwards
    a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC)], pins(&[&alice, &bob])).unwrap();
    assert_eq!(a.merge_pending_commit(g).unwrap(), 1);
}

#[test]
fn last_resort_key_package_is_flagged_and_joinable() {
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, None);
    let lr = b.generate_last_resort_key_package(SUITE_CLASSIC).unwrap();
    assert!(lr.last_resort);
    let reg = b.generate_key_packages(3, SUITE_CLASSIC).unwrap();
    assert_eq!(reg.len(), 3);
    assert!(reg.iter().all(|k| !k.last_resort));
    let g = b"g".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = a.add_members(g.clone(), vec![lr.key_package], pins(&[&alice, &bob])).unwrap();
    a.merge_pending_commit(g.clone()).unwrap();
    b.process_welcome(out.welcome.unwrap(), pins(&[&alice, &bob])).unwrap();
}

#[test]
fn linked_device_of_same_user_joins_and_reads() {
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a1 = first_device(&alice, None);
    // alice's second device: its own keys, credential signed by device 1 holding the ASK
    let a2 = MlsEngine::open_in_memory(KEY.to_vec()).unwrap();
    let dk = a2.ensure_device_keys().unwrap();
    let cred = a1.sign_credential_for_device("alice".into(), dk.sig_pub, dk.hpke_pub, 2).unwrap();
    a2.install_credential(cred, alice.ask.public.clone()).unwrap();
    let b = first_device(&bob, None);
    let g = b"g".to_vec();
    let all = pins(&[&alice, &bob]);
    b.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = b.add_members(g.clone(), vec![kp(&a1, SUITE_CLASSIC), kp(&a2, SUITE_CLASSIC)], all.clone()).unwrap();
    b.merge_pending_commit(g.clone()).unwrap();
    let w = out.welcome.unwrap();
    a1.process_welcome(w.clone(), all.clone()).unwrap();
    a2.process_welcome(w, all).unwrap();
    let m = b.encrypt(g.clone(), b"to both devices".to_vec(), None).unwrap();
    assert_eq!(a1.decrypt(g.clone(), m.ciphertext.clone()).unwrap().plaintext, b"to both devices");
    assert_eq!(a2.decrypt(g, m.ciphertext).unwrap().plaintext, b"to both devices");
    // a credential naming other keys is refused
    let a3 = MlsEngine::open_in_memory(KEY.to_vec()).unwrap();
    a3.ensure_device_keys().unwrap();
    let wrong = a1.sign_credential_for_device("alice".into(), vec![1; 32], vec![2; 32], 3).unwrap();
    assert!(a3.install_credential(wrong, alice.ask.public.clone()).is_err());
}

#[test]
fn state_survives_reopen_and_wrong_key_fails() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("keystore.sqlite");
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a = first_device(&alice, Some(path.clone()));
    let b = first_device(&bob, None);
    let g = b"g".to_vec();
    let all = pins(&[&alice, &bob]);
    b.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = b.add_members(g.clone(), vec![kp(&a, SUITE_CLASSIC)], all.clone()).unwrap();
    b.merge_pending_commit(g.clone()).unwrap();
    a.process_welcome(out.welcome.unwrap(), all).unwrap();
    let m1 = b.encrypt(g.clone(), b"one".to_vec(), None).unwrap();
    let m2 = b.encrypt(g.clone(), b"two".to_vec(), None).unwrap();
    assert_eq!(a.decrypt(g.clone(), m1.ciphertext).unwrap().plaintext, b"one");
    drop(a);
    let a = MlsEngine::open(path.to_string_lossy().into(), KEY.to_vec()).unwrap();
    assert_eq!(a.decrypt(g.clone(), m2.ciphertext).unwrap().plaintext, b"two");
    drop(a);
    // wrong keystore key: rows do not decrypt (and are not even found: row keys differ)
    let bad = MlsEngine::open(path.to_string_lossy().into(), vec![1u8; 32]).unwrap();
    assert!(bad.group_exists(g.clone()).is_err() || !bad.group_exists(g).unwrap());
    // no plaintext leaks into the file
    let raw = std::fs::read(&path).unwrap();
    assert!(!raw.windows(5).any(|w| w == b"room-" || w == b"alice"));
}

#[test]
fn two_connections_share_state_and_never_go_stale() {
    // Two engines on one file = app + notification extension.
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("keystore.sqlite");
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let app = first_device(&alice, Some(path.clone()));
    let nse = MlsEngine::open(path.to_string_lossy().into(), KEY.to_vec()).unwrap();
    let b = first_device(&bob, None);
    let g = b"g".to_vec();
    let all = pins(&[&alice, &bob]);
    b.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = b.add_members(g.clone(), vec![kp(&app, SUITE_CLASSIC)], all.clone()).unwrap();
    b.merge_pending_commit(g.clone()).unwrap();
    app.process_welcome(out.welcome.unwrap(), all).unwrap();

    let msgs: Vec<_> = (0..40).map(|i| b.encrypt(g.clone(), format!("m{i}").into_bytes(), None).unwrap().ciphertext).collect();
    // nse decrypts message 0; the app (which never saw it) must treat it as already consumed
    assert_eq!(nse.decrypt(g.clone(), msgs[0].clone()).unwrap().plaintext, b"m0");
    assert!(app.decrypt(g.clone(), msgs[0].clone()).is_err(), "shared state: replay refused");
    // now interleave from two threads, each message exactly once
    let app = Arc::new(app);
    let nse = Arc::new(nse);
    let mut hs = vec![];
    for (who, eng) in [(0usize, app.clone()), (1usize, nse.clone())] {
        let msgs = msgs.clone();
        let g = g.clone();
        hs.push(std::thread::spawn(move || {
            let mut got = vec![];
            for (i, m) in msgs.iter().enumerate().skip(1) {
                if i % 2 == who {
                    let d = eng.decrypt(g.clone(), m.clone()).unwrap();
                    got.push((i, d.plaintext));
                }
            }
            got
        }));
    }
    for h in hs {
        for (i, pt) in h.join().unwrap() {
            assert_eq!(pt, format!("m{i}").into_bytes());
        }
    }
    // and a commit applied through one connection is visible to the other
    let su = b.self_update(g.clone()).unwrap();
    b.merge_pending_commit(g.clone()).unwrap();
    nse.process_commit(g.clone(), su.commit, pins(&[&alice, &bob])).unwrap();
    assert_eq!(app.group_epoch(g).unwrap(), 2);
}

#[test]
fn signals_via_engine() {
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, None);
    let bk = b.device_keys().unwrap();
    let s = a.seal_signal(bk.hpke_pub.clone(), b"offer sdp".to_vec(), b"call|1".to_vec()).unwrap();
    let o = b.open_signal(s, b"call|1".to_vec(), pins(&[&alice])).unwrap();
    assert_eq!(o.payload, b"offer sdp");
    assert_eq!(o.sender_user_id, "alice");
}

#[test]
fn batch_encrypt_decrypt_isolates_failures_and_stays_consistent() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("k.sqlite");
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, Some(path.clone()));
    let all = pins(&[&alice, &bob]);
    let g = b"g".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC)], all.clone()).unwrap();
    a.merge_pending_commit(g.clone()).unwrap();
    b.process_welcome(out.welcome.unwrap(), all).unwrap();

    let items: Vec<EncryptItem> =
        (0..20).map(|i| EncryptItem { plaintext: format!("m{i}").into_bytes(), history_message_id: if i == 3 { Some("h3".into()) } else { None } }).collect();
    let enc = a.encrypt_batch(g.clone(), items).unwrap();
    assert_eq!(enc.len(), 20);
    assert!(enc[3].history_ciphertext.is_some() && enc[4].history_ciphertext.is_none());
    // batch with a replay and garbage in the middle: those fail, the rest succeed in order
    let mut cts: Vec<Vec<u8>> = enc.iter().map(|e| e.ciphertext.clone()).collect();
    cts.insert(5, cts[0].clone());
    cts.insert(9, vec![1, 2, 3]);
    let res = b.decrypt_batch(g.clone(), cts).unwrap();
    assert_eq!(res.len(), 22);
    assert!(res[5].is_err() && res[9].is_err());
    let got: Vec<String> = res.iter().filter_map(|r| r.as_ref().ok()).map(|d| String::from_utf8(d.plaintext.clone()).unwrap()).collect();
    assert_eq!(got, (0..20).map(|i| format!("m{i}")).collect::<Vec<_>>());
    // state persisted: a fresh engine on the same file refuses a replay, and keeps working
    let b2 = MlsEngine::open(path.to_string_lossy().into(), KEY.to_vec()).unwrap();
    assert!(b2.decrypt(g.clone(), enc[7].ciphertext.clone()).is_err());
    let m = a.encrypt(g.clone(), b"after".to_vec(), None).unwrap();
    assert_eq!(b2.decrypt(g.clone(), m.ciphertext).unwrap().plaintext, b"after");
    // and the original engine notices b2's write (cache invalidated by data_version)
    let m = a.encrypt(g.clone(), b"after2".to_vec(), None).unwrap();
    assert_eq!(b.decrypt(g.clone(), m.ciphertext).unwrap().plaintext, b"after2");
}

#[test]
fn cached_group_is_invalidated_by_another_connection_commit() {
    // app caches the group, the NSE advances it (commit), the app must see the new epoch.
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("k.sqlite");
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let app = first_device(&alice, Some(path.clone()));
    let nse = MlsEngine::open(path.to_string_lossy().into(), KEY.to_vec()).unwrap();
    let b = first_device(&bob, None);
    let all = pins(&[&alice, &bob]);
    let g = b"g".to_vec();
    b.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = b.add_members(g.clone(), vec![kp(&app, SUITE_CLASSIC)], all.clone()).unwrap();
    b.merge_pending_commit(g.clone()).unwrap();
    app.process_welcome(out.welcome.unwrap(), all.clone()).unwrap();
    let m0 = b.encrypt(g.clone(), b"x".to_vec(), None).unwrap().ciphertext;
    assert_eq!(app.decrypt(g.clone(), m0).unwrap().plaintext, b"x"); // app now has it cached
    let c = b.self_update(g.clone()).unwrap();
    b.merge_pending_commit(g.clone()).unwrap();
    nse.process_commit(g.clone(), c.commit, all).unwrap(); // other connection advances the epoch
    let m1 = b.encrypt(g.clone(), b"y".to_vec(), None).unwrap();
    assert_eq!(m1.epoch, 2);
    assert_eq!(app.decrypt(g.clone(), m1.ciphertext).unwrap().plaintext, b"y");
    assert_eq!(app.group_epoch(g).unwrap(), 2);
}

/// Every commit carries the GroupInfo of the epoch it CREATES, while still pending, so a caller can post
/// commit + GroupInfo and only then merge (or discard on rejection).
#[test]
fn pending_commit_carries_group_info_for_the_new_epoch() {
    let (alice, bob, carol, dave) = (User::new("alice"), User::new("bob"), User::new("carol"), User::new("dave"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, None);
    let c = first_device(&carol, None);
    let all = pins(&[&alice, &bob, &carol, &dave]);
    let g = b"gi".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();

    // add: GroupInfo present before merge, merged state is untouched, discard leaves epoch 0
    let out = a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC)], all.clone()).unwrap();
    assert!(out.group_info.is_some());
    assert_eq!(a.group_epoch(g.clone()).unwrap(), 0);
    a.discard_pending_commit(g.clone()).unwrap();
    assert_eq!(a.group_epoch(g.clone()).unwrap(), 0);

    let out = a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC), kp(&c, SUITE_CLASSIC)], all.clone()).unwrap();
    let gi1 = out.group_info.clone().unwrap();
    assert_eq!(a.merge_pending_commit(g.clone()).unwrap(), 1);
    let w = out.welcome.unwrap();
    b.process_welcome(w.clone(), all.clone()).unwrap();
    c.process_welcome(w, all.clone()).unwrap();

    // remove: also carries one (epoch 2), and it is a usable external-join GroupInfo for that epoch
    let cl = c.group_members(g.clone()).unwrap().into_iter().find(|m| m.is_self).unwrap().leaf_index;
    let rm = a.remove_members(g.clone(), vec![cl]).unwrap();
    let gi2 = rm.group_info.clone().expect("remove carries group info");
    assert_ne!(gi1, gi2);
    assert_eq!(a.merge_pending_commit(g.clone()).unwrap(), 2);
    b.process_commit(g.clone(), rm.commit, all.clone()).unwrap();

    let d = first_device(&dave, None);
    let (gid, ec) = d.external_join(gi2, all.clone()).unwrap();
    assert_eq!(gid, g);
    assert!(ec.group_info.is_some());
    a.process_commit(g.clone(), ec.commit.clone(), all.clone()).unwrap();
    b.process_commit(g.clone(), ec.commit, all.clone()).unwrap();
    d.merge_pending_commit(g.clone()).unwrap();
    let m = d.encrypt(g.clone(), b"hi".to_vec(), None).unwrap();
    assert_eq!(a.decrypt(g.clone(), m.ciphertext).unwrap().plaintext, b"hi");

    // self update too
    let su = a.self_update(g.clone()).unwrap();
    assert!(su.group_info.is_some());
}

/// The app posts a commit's added leaf indexes BEFORE merging, so it predicts them: removals first,
/// then each add takes the lowest free leaf index (the app's `E2eeMaintenance.predictLeaves` rule).
#[test]
fn change_members_removes_and_adds_in_one_commit_with_predictable_leaves() {
    let (alice, bob, carol, dave, erin) = (User::new("alice"), User::new("bob"), User::new("carol"), User::new("dave"), User::new("erin"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, None);
    let c = first_device(&carol, None);
    let d = first_device(&dave, None);
    let e = first_device(&erin, None);
    let all = pins(&[&alice, &bob, &carol, &dave, &erin]);
    let g = b"leaves".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC), kp(&c, SUITE_CLASSIC)], all.clone()).unwrap();
    a.merge_pending_commit(g.clone()).unwrap();
    b.process_welcome(out.welcome.clone().unwrap(), all.clone()).unwrap();
    c.process_welcome(out.welcome.unwrap(), all.clone()).unwrap();

    assert!(a.change_members(g.clone(), vec![], vec![], all.clone()).is_err());

    // remove bob (leaf 1) and add dave + erin in ONE commit: dave -> 1, erin -> 3
    let ch = a.change_members(g.clone(), vec![1], vec![kp(&d, SUITE_CLASSIC), kp(&e, SUITE_CLASSIC)], all.clone()).unwrap();
    assert_eq!(ch.epoch_before, 1);
    assert!(ch.group_info.is_some());
    assert_eq!(a.group_epoch(g.clone()).unwrap(), 1);
    assert_eq!(a.merge_pending_commit(g.clone()).unwrap(), 2);
    let ms = a.group_members(g.clone()).unwrap();
    let idx = |sig: &[u8]| ms.iter().find(|m| m.device_sig_pub == sig).unwrap().leaf_index;
    assert_eq!(idx(&d.device_keys().unwrap().sig_pub), 1);
    assert_eq!(idx(&e.device_keys().unwrap().sig_pub), 3);
    assert!(!ms.iter().any(|m| m.user_id == "bob"));

    // the others apply it: carol sees bob removed, dave and erin join by the one welcome
    let w = ch.welcome.unwrap();
    let ca = c.process_commit(g.clone(), ch.commit.clone(), all.clone()).unwrap();
    assert_eq!(ca.removed.len(), 1);
    assert_eq!(ca.added.len(), 2);
    let bc = b.process_commit(g.clone(), ch.commit, all.clone()).unwrap();
    assert!(bc.self_removed);
    d.process_welcome(w.clone(), all.clone()).unwrap();
    e.process_welcome(w, all.clone()).unwrap();
    let m = d.encrypt(g.clone(), b"hello".to_vec(), None).unwrap();
    assert_eq!(c.decrypt(g.clone(), m.ciphertext).unwrap().plaintext, b"hello");

    // remove-only and add-only forms work too
    let rm = a.change_members(g.clone(), vec![3], vec![], all).unwrap();
    assert!(rm.welcome.is_none());
}

#[test]
fn decrypt_staged_parks_plaintext_in_the_same_transaction_and_honours_the_backlog_cap() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("k.sqlite");
    let (alice, bob) = (User::new("alice"), User::new("bob"));
    let a = first_device(&alice, None);
    let b = first_device(&bob, Some(path.clone()));
    let all = pins(&[&alice, &bob]);
    let g = b"g".to_vec();
    a.create_group(g.clone(), SUITE_CLASSIC).unwrap();
    let out = a.add_members(g.clone(), vec![kp(&b, SUITE_CLASSIC)], all.clone()).unwrap();
    a.merge_pending_commit(g.clone()).unwrap();
    b.process_welcome(out.welcome.unwrap(), all).unwrap();

    let m1 = a.encrypt(g.clone(), b"hello".to_vec(), None).unwrap().ciphertext;
    let m2 = a.encrypt(g.clone(), b"second".to_vec(), None).unwrap().ciphertext;
    let m3 = a.encrypt(g.clone(), b"third".to_vec(), None).unwrap().ciphertext;

    // The "extension" is a second engine on the same file.
    let nse = MlsEngine::open(path.to_string_lossy().into(), KEY.to_vec()).unwrap();
    let d = nse.decrypt_staged(g.clone(), m1.clone(), 2).unwrap();
    assert_eq!((d.plaintext.as_slice(), d.sender_user_id.as_str()), (&b"hello"[..], "alice"));
    // the key is consumed: the app cannot decrypt it again ...
    assert!(b.decrypt(g.clone(), m1.clone()).is_err());
    // ... but the plaintext is staged under entry 1 and seq says so
    assert_eq!(b.meta_get("nse/seq".into()).unwrap().unwrap(), 1u64.to_be_bytes());
    let rec = b.meta_get("nse/e/1".into()).unwrap().unwrap();
    assert_eq!(&rec[..32], &mh_crypto::util::sha256(&m1)[..]);
    let slen = u32::from_be_bytes(rec[44..48].try_into().unwrap()) as usize;
    assert_eq!(&rec[48..48 + slen], b"alice");
    assert_eq!(&rec[48 + slen..], b"hello");

    // a failing decrypt stages nothing and consumes nothing
    assert!(nse.decrypt_staged(g.clone(), vec![1, 2, 3], 2).is_err());
    assert_eq!(b.meta_get("nse/seq".into()).unwrap().unwrap(), 1u64.to_be_bytes());

    // cap: second fits (backlog 1 < 2), third is refused with state untouched, the app reads it
    nse.decrypt_staged(g.clone(), m2, 2).unwrap();
    assert!(nse.decrypt_staged(g.clone(), m3.clone(), 2).is_err());
    assert_eq!(b.decrypt(g.clone(), m3).unwrap().plaintext, b"third");
    // once the app advances its cursor the extension can stage again
    b.meta_put("nse/cursor".into(), 2u64.to_be_bytes().to_vec()).unwrap();
    let m4 = a.encrypt(g.clone(), b"fourth".to_vec(), None).unwrap().ciphertext;
    nse.decrypt_staged(g.clone(), m4, 2).unwrap();
    assert!(nse.meta_get("nse/e/3".into()).unwrap().is_some());
}
