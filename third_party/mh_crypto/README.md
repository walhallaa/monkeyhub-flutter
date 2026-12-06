# mh_crypto

MonkeyHub E2EE core, standalone (no Flutter, no network). One crate holds everything cryptographic so the
app, the iOS/macOS notification extension and (later) the web build run the same code. Design:
`docs/design/e2ee.html` (sections 4, 12, 14, 16). The public surface is flutter_rust_bridge friendly:
plain structs, `Vec<u8>`, `String`, `Result<_, String>`.

## Module map

| module | what |
|---|---|
| `engine` (feature `storage`) | `MlsEngine`: OpenMLS 0.9.2 over the encrypted SQLite keystore: key packages, groups, commits, welcomes, external join, encrypt/decrypt (+ batch), history key export |
| `kvstore` (feature `storage`) | `SqlStorage`: OpenMLS `StorageProvider` over SQLite (adapted from `openmls_memory_storage`) |
| `identity` | account signing key (ASK), device keys, ASK-signed device credentials, pin verification |
| `signal` | sealed call signals (HPKE + device signature + credential), SDP fingerprint helpers |
| `media` | chunked AES-256-GCM STREAM AEAD for attachments (64 KiB segments, Padme padding, random-access decrypt) |
| `push` | push envelope v1 (sealed notification payload, thread/collapse ids) |
| `frank` | message franking tag |
| `archive` | recovery phrase wrap key, archive key, ASK / history-key wrapping |
| `suite` | ciphersuite ids and the PQ gate |
| `util` | RNG, HKDF/HMAC, AES-GCM wrap, Padme |

## API summary

- `MlsEngine::open(path, db_key32)` / `open_in_memory`; `ensure_device_keys`, `set_ask`, `issue_own_credential`,
  `install_credential`, `generate_key_packages`, `generate_last_resort_key_package`.
- Groups: `create_group`, `add_members`, `remove_members`, `self_update`, `merge_pending_commit`,
  `discard_pending_commit`, `process_welcome`, `external_join`, `process_commit`, `export_group_info`,
  `group_epoch`, `group_members`, `list_groups`, `delete_group`. A commit we create is PENDING until the server
  accepted it (one writer per epoch).
- Messages: `encrypt`, `decrypt`, and the batch forms `encrypt_batch(gid, Vec<EncryptItem>)` /
  `decrypt_batch(gid, Vec<ct>) -> Vec<Result<Decrypted, String>>` (one transaction; each message gets its own result,
  a replay or garbage ciphertext fails alone; storage errors fail the whole call). Use `decrypt_batch` for backlog /
  preview loads.
- History: `export_history_key`, `history_seal`, `history_open`.
- Media: `media_encrypt`, `MediaEncryptor` (streaming), `media_decrypt`, `media_decrypt_segment(_trimmed)`,
  `media_layout`, `media_segment_range`.

## Credential format (v1)

Also the MLS BasicCredential identity, so peers verify the chain to the user's ASK without any server:

```
version(1)=1 | userIdLen u16 BE | userId (UTF-8) | deviceSigPub(32) | deviceHpkePub(32) | createdAt i64 BE (ms) | signature(64)
signature = Ed25519(ASK, "mh-device-cred-v1" 0x00 | every preceding byte)
```

Every leaf is checked against caller-supplied pins (`PinnedAsk`) before a welcome is persisted or a commit merged;
a missing pin errors with "unknown ASK for user X".

## Storage design

- One SQLite file (`kv`, `mh_groups`, `mh_meta` tables). Row key = HMAC-SHA256(kk, storageKey), so group ids and
  labels never appear on disk. Row value = AES-256-GCM(vk, nonce | ct) with the row key as AAD (rows cannot be
  swapped). kk and vk are HKDF-derived from the caller's 32-byte keystore key.
- WAL + `synchronous=NORMAL`. Every public engine method is one `BEGIN IMMEDIATE` transaction (the cross-process
  write lock), so the app and the notification extension (two processes, one file) serialise and can never act on
  stale state (`two_connections_share_state_and_never_go_stale`).
- Speed layer, safe across processes: writes inside a transaction are buffered and sealed once at commit (a batch of
  N messages writes the MessageSecrets row once). `encrypt`/`decrypt`/batches reuse the loaded `MlsGroup` and signer
  from memory, validated at transaction start with SQLite `PRAGMA data_version` (changes only when ANOTHER
  connection commits). Any other operation clears the cache, a failed transaction drops it.
  Tests: `cached_group_is_invalidated_by_another_connection_commit`.

## History key sidecar

`encrypt(.., Some(message_id))` also returns a sidecar: AES-256-GCM(HKDF(epochHistoryKey, messageId), padded
plaintext). The epoch history key is the MLS exporter `("mh-history-v1", groupId, 32)`, identical for every member;
wrap it under the archive key (`archive::wrap_history_key`) and upload. A new device opens sidecars with
`history_open` and no group state.

## PQ gate

`SUITE_CLASSIC` (0x0001) is the default. The hybrid ML-KEM-768 + X25519 suite (0x004F, feature `pq`) works but its
code point is provisional (draft-ietf-mls-pq-ciphersuites), and state persisted under a changed code point would
strand every room. `suite::PQ_SUITE_FINAL` is `false`; flip it when the draft is final and move groups with one
ReInit (design doc 4.1).

## Features

- `storage` (default): `engine`, `kvstore`, rusqlite (bundled SQLite). Native only.
- `pq` (default): hybrid PQ ciphersuite. Costs ~2x on commits (table below).

## Hardware crypto (what a consumer must carry)

Nothing. `aes-gcm` is 0.11 (aes 0.9 / polyval 0.7 / sha2 0.11), which runtime-detect ARMv8 AES+PMULL+SHA2 and x86
AES-NI/CLMUL/SHA-NI through `cpufeatures`: no `RUSTFLAGS`, no `.cargo/config.toml`. (aes 0.8 / aes-gcm 0.10 needed
`--cfg aes_armv8 --cfg polyval_armv8`, and Cargokit overwrites `CARGO_ENCODED_RUSTFLAGS` on Android so a config file
would not even have been honoured there.)

OpenMLS's own provider (`openmls_rust_crypto` 0.6) still pulls aes-gcm 0.10, i.e. software AES for the MLS
application-message layer. Measured: forcing those cfg flags changes text encrypt only 151 -> 144 us, so it is not
worth carrying flags for; the X25519/Ed25519 field arithmetic dominates there. Everything this crate does itself
(media, push, signal, history, row sealing) uses the autodetecting 0.11 path.

The consumer (`third_party/convex_flutter/rust`) only has to re-resolve its `Cargo.lock` (`cargo update -p mh_crypto`)
so it picks up aes-gcm 0.11.

## wasm

`cargo build --target wasm32-unknown-unknown --no-default-features [--features pq]` builds (debug and release).
Enabled by target-specific dependencies in `Cargo.toml` (getrandom 0.2 `js`, getrandom 0.4 `wasm_js`, openmls `js`)
and `.cargo/config.toml` (`--cfg getrandom_backend="wasm_js"`). A crate that depends on mh_crypto for wasm must set
that same rustflag itself (rustflags in a dependency's config are not inherited). Pure-crypto modules and the MLS
types compile; `engine`/`kvstore` do not (SQLite needs a C sysroot) and there is no IndexedDB storage yet, so MLS on
the web still needs a wasm `StorageProvider`.

## Bench (release, Apple Silicon, `cargo run --release --example bench`, machine shared so +-15%)

| | before | after |
|---|---|---|
| text encrypt (single, file DB) | ~250 us | ~90 us |
| text decrypt (single) | ~250 us | ~90 us |
| encrypt_batch 200 | n/a | ~7 ms (35 us/msg) |
| decrypt_batch 200 (previews) | 61 ms | ~11 ms (54 us/msg) |
| 50-member commit + merge, classic | 8.4 ms | ~3.6 ms |
| 50-member process commit, classic | 5.5 ms | ~2.0 ms |
| 50-member commit + merge / process, pq | 39 / 27 ms | ~14 / 9 ms |
| media 64 MiB one-shot encrypt incl. SHA-256 | 40 MB/s | ~1.1 GB/s |
| media 64 MiB decrypt | 135 MB/s | ~3.7 GB/s |
| media 64 MiB streaming encrypt | 125 MB/s | ~1.3 GB/s |
| push envelope seal+open (512 B) | | ~2 us |

Commit cost breakdown (50 members, classic): loading the group is ~0.32 ms (12 rows of JSON); the rest is OpenMLS
HPKE (X25519 field multiplications in curve25519-dalek's serial backend, about two thirds of sampled CPU) and tree
hashing; our credential verification is one Ed25519 verify per new leaf. The remainder is inside OpenMLS / the HPKE
backend, not ours.

The old one-shot media figure came from `Vec::drain(..segment)` on the whole buffered file (a memmove of the rest of
the file per 64 KiB segment, quadratic); segments are now sealed straight from the input slice, in place, with no
per-segment allocations.

## Licence note

`kvstore.rs` adapts `openmls_memory_storage` 0.6.0 (MIT, (c) OpenMLS Authors): the key construction and trait method
bodies are upstream's; only the in-memory map is replaced by the encrypted SQLite table (plus the write-back buffer).
The MIT notice must ship with distributions of this crate.
