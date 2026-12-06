//! cargo run --release --example bench
use mh_crypto::engine::*;
use mh_crypto::identity::*;
use mh_crypto::media::*;
use mh_crypto::suite::*;
use std::time::Instant;

const KEY: [u8; 32] = [7u8; 32];

fn dev(uid: &str, ask: &KeyPair, path: Option<&std::path::Path>) -> MlsEngine {
    let e = match path {
        Some(p) => MlsEngine::open(p.to_string_lossy().into(), KEY.to_vec()).unwrap(),
        None => MlsEngine::open_in_memory(KEY.to_vec()).unwrap(),
    };
    e.ensure_device_keys().unwrap();
    e.set_ask(ask.secret.clone()).unwrap();
    e.issue_own_credential(uid.into(), 1).unwrap();
    e
}

fn stats(name: &str, mut v: Vec<f64>) {
    v.sort_by(|a, b| a.partial_cmp(b).unwrap());
    let n = v.len();
    let mean = v.iter().sum::<f64>() / n as f64;
    println!("{name:<46} n={n:<5} mean {:>9.1} us  p50 {:>9.1}  p95 {:>9.1}", mean, v[n / 2], v[n * 95 / 100]);
}

fn msg_bench(suite: u16, label: &str) {
    let dir = tempfile::tempdir().unwrap();
    let (ua, ub) = (ask_generate(), ask_generate());
    let pins = vec![
        PinnedAsk { user_id: "a".into(), ask_pub: ua.public.clone() },
        PinnedAsk { user_id: "b".into(), ask_pub: ub.public.clone() },
    ];
    let a = dev("a", &ua, Some(&dir.path().join("a.sqlite")));
    let b = dev("b", &ub, Some(&dir.path().join("b.sqlite")));
    let g = b"g".to_vec();
    a.create_group(g.clone(), suite).unwrap();
    let kp = b.generate_key_packages(1, suite).unwrap().remove(0).key_package;
    let out = a.add_members(g.clone(), vec![kp], pins.clone()).unwrap();
    a.merge_pending_commit(g.clone()).unwrap();
    b.process_welcome(out.welcome.unwrap(), pins).unwrap();
    let text = "hey, are we still on for tonight? bring the charger".as_bytes().to_vec();
    let mut enc = vec![];
    let mut cts = vec![];
    for _ in 0..1000 {
        let t = Instant::now();
        let c = a.encrypt(g.clone(), text.clone(), None).unwrap().ciphertext;
        enc.push(t.elapsed().as_secs_f64() * 1e6);
        cts.push(c);
    }
    stats(&format!("[{label}] text encrypt (file DB, WAL)"), enc);
    let mut dec = vec![];
    for c in cts.iter().take(800) {
        let t = Instant::now();
        b.decrypt(g.clone(), c.clone()).unwrap();
        dec.push(t.elapsed().as_secs_f64() * 1e6);
    }
    stats(&format!("[{label}] text decrypt (one tx per message)"), dec);
    let t = Instant::now();
    for c in cts.iter().skip(800) {
        b.decrypt(g.clone(), c.clone()).unwrap();
    }
    println!("[{label}] 200 decrypts, one tx each                    total {:.1} ms", t.elapsed().as_secs_f64() * 1e3);
    // 200 more, to measure the batch figure from a fresh stream
    let cts2: Vec<_> = (0..200).map(|_| a.encrypt(g.clone(), text.clone(), None).unwrap().ciphertext).collect();
    let t = Instant::now();
    for c in &cts2 {
        b.decrypt(g.clone(), c.clone()).unwrap();
    }
    println!("[{label}] 200 decrypts (fresh stream)                  total {:.1} ms", t.elapsed().as_secs_f64() * 1e3);
    // batch APIs: one transaction for the whole backlog
    let items: Vec<EncryptItem> = (0..200).map(|_| EncryptItem { plaintext: text.clone(), history_message_id: None }).collect();
    let t = Instant::now();
    let cts3 = a.encrypt_batch(g.clone(), items).unwrap();
    println!("[{label}] encrypt_batch 200                            total {:.1} ms", t.elapsed().as_secs_f64() * 1e3);
    let t = Instant::now();
    let r = b.decrypt_batch(g.clone(), cts3.into_iter().map(|o| o.ciphertext).collect()).unwrap();
    assert!(r.iter().all(|x| x.is_ok()));
    println!("[{label}] decrypt_batch 200 (previews)                 total {:.1} ms", t.elapsed().as_secs_f64() * 1e3);
}

fn commit_bench(suite: u16, label: &str, n: usize) {
    let users: Vec<KeyPair> = (0..n).map(|_| ask_generate()).collect();
    let pins: Vec<PinnedAsk> = users.iter().enumerate().map(|(i, u)| PinnedAsk { user_id: format!("u{i}"), ask_pub: u.public.clone() }).collect();
    let devs: Vec<MlsEngine> = users.iter().enumerate().map(|(i, u)| dev(&format!("u{i}"), u, None)).collect();
    let t = Instant::now();
    let kps: Vec<Vec<u8>> = devs[1..].iter().map(|d| d.generate_key_packages(1, suite).unwrap().remove(0).key_package).collect();
    let kp_ms = t.elapsed().as_secs_f64() * 1e3 / (n - 1) as f64;
    let g = b"big".to_vec();
    devs[0].create_group(g.clone(), suite).unwrap();
    let t = Instant::now();
    let out = devs[0].add_members(g.clone(), kps, pins.clone()).unwrap();
    devs[0].merge_pending_commit(g.clone()).unwrap();
    let add_ms = t.elapsed().as_secs_f64() * 1e3;
    let w = out.welcome.unwrap();
    let t = Instant::now();
    devs[1].process_welcome(w.clone(), pins.clone()).unwrap();
    let welcome_ms = t.elapsed().as_secs_f64() * 1e3;
    for d in &devs[2..] {
        d.process_welcome(w.clone(), pins.clone()).unwrap();
    }
    let mut mk = vec![];
    let mut ap = vec![];
    // member 1 (not the creator) commits; creator and member 2 apply
    for _ in 0..5 {
        let t = Instant::now();
        let c = devs[1].self_update(g.clone()).unwrap();
        devs[1].merge_pending_commit(g.clone()).unwrap();
        mk.push(t.elapsed().as_secs_f64() * 1e3);
        let t = Instant::now();
        devs[0].process_commit(g.clone(), c.commit.clone(), pins.clone()).unwrap();
        ap.push(t.elapsed().as_secs_f64() * 1e3);
        for d in &devs[2..] {
            d.process_commit(g.clone(), c.commit.clone(), pins.clone()).unwrap();
        }
    }
    let avg = |v: &Vec<f64>| v.iter().sum::<f64>() / v.len() as f64;
    let gi = devs[0].export_group_info(g.clone()).unwrap();
    println!(
        "[{label}] {n}-member group: key package {kp_ms:.2} ms ea | add {} members {add_ms:.1} ms | welcome join {welcome_ms:.2} ms | self-update commit+merge {:.2} ms | process commit {:.2} ms | GroupInfo {} KB",
        n - 1,
        avg(&mk),
        avg(&ap),
        gi.len() / 1024
    );
}

fn media_bench() {
    let n = 64 * 1024 * 1024;
    let pt: Vec<u8> = (0..n).map(|i| (i % 251) as u8).collect();
    let key = media_generate_key();
    let t = Instant::now();
    let (blob, info) = media_encrypt(key.clone(), pt.clone()).unwrap();
    let e = t.elapsed().as_secs_f64();
    let t = Instant::now();
    let out = media_decrypt(key.clone(), n as u64, blob).unwrap();
    let d = t.elapsed().as_secs_f64();
    assert_eq!(out.len(), n);
    println!("media 64 MiB encrypt (incl. SHA-256 of ct): {:.0} MB/s | decrypt: {:.0} MB/s | cipher_len {}", n as f64 / 1e6 / e, n as f64 / 1e6 / d, info.cipher_len);
    // streaming path, 1 MiB chunks
    let t = Instant::now();
    let mut enc = MediaEncryptor::new(key, n as u64).unwrap();
    let mut total = 0usize;
    for ch in pt.chunks(1 << 20) {
        total += enc.push(ch.to_vec()).unwrap().len();
    }
    total += enc.finish().unwrap().0.len();
    println!("media 64 MiB streaming encrypt (1 MiB chunks): {:.0} MB/s ({} B out)", n as f64 / 1e6 / t.elapsed().as_secs_f64(), total);
}

fn main() {
    println!("default suite: 0x{:04x}; supported: {:04x?}", default_suite(), supported_suites());
    for s in supported_suites() {
        let label = if s == SUITE_CLASSIC { "classic" } else { "pq-hybrid" };
        msg_bench(s, label);
        commit_bench(s, label, 50);
    }
    media_bench();
    let push_key = vec![1u8; 32];
    let t = Instant::now();
    for _ in 0..10_000 {
        let e = mh_crypto::push::push_seal(push_key.clone(), vec![0u8; 512]).unwrap();
        mh_crypto::push::push_open(push_key.clone(), e).unwrap();
    }
    println!("push envelope seal+open (512 B): {:.2} us", t.elapsed().as_secs_f64() * 1e6 / 10_000.0);
}
