# Local patches to convex_flutter 3.0.1

Vendored from `pub.dev/convex_flutter-3.0.1` and wired up through
`dependency_overrides` in the app's `pubspec.yaml`. `example/`, `doc/` and
`test_driver/` were dropped; nothing else differs from the published package
except the changes below, each bracketed by `monkeyhub patch` comments so the
whole delta is greppable.

There are five independent patch sets:

1. **The web reconnect loop** — five defects in
   `lib/src/impl/convex_client_web.dart`, described below.
2. **The native zombie socket** — `rust/src/lib.rs` plus the thin Dart shims
   that expose it, described in [Native: a real reconnect](#native-a-real-reconnect).
3. **The macOS archive** — `cargokit/build_pod.sh`, described in
   [macOS: the deployment target and proc-macros](#macos-the-deployment-target-and-proc-macros).
4. **Binary size** — a `[profile.release]` in `rust/Cargo.toml` (fat LTO, one
   codegen unit, symbols stripped, opt-level unchanged). An iOS arm64 cdylib
   went from 4.5 MB to 2.6 MB; the shipped framework was 9.7 MB.

5. **E2EE bridge (mh_crypto)** — the standalone crypto crate linked into this
   same native library; described in [E2EE bridge](#e2ee-bridge-mh_crypto).

Regenerate after touching `rust/src/lib.rs`:

```sh
cargo install flutter_rust_bridge_codegen --version 2.11.1 --locked
cd third_party/convex_flutter && flutter_rust_bridge_codegen generate
flutter clean          # see the warning in the native section
```

## Why

The web client got into a reconnect loop it could not leave: the banner sat on
"reconnecting…" indefinitely while mutations kept succeeding, and a sent message
stayed on "SENDING" on the sender's screen after the recipient's phone had
already displayed it.

The client log made this look like a server fault — every episode opened with
`Close code: 1011, reason: "InternalServerError"`. The deployment's log says
otherwise: the client was feeding the server a protocol error (defect 4), and
1011 is what the server closes the connection over. The hangup was the
*consequence*. Worth remembering the next time this shape appears — a socket
that keeps dying is not automatically evidence about the far end.

Five separate defects compounded into that:

### 1. A deliberate close is indistinguishable from the connection dropping

`onclose` scheduled a reconnect for *any* socket. But `_connect()` and
`reconnect()` both close sockets on purpose, and `onclose` fires asynchronously,
after `_ws` has already been reassigned. So closing an old socket dragged the
live connection's reported state down to `connecting` and scheduled a teardown
of the socket that had just replaced it, ~1s later.

That is self-sustaining: every heal produces the close that triggers the next
heal. In the log it reads as `Manual reconnect requested` → `Executing reconnect
attempt 0`, over and over.

**Fix:** the handler now returns early unless the socket that closed is the
current one. Sockets closed on purpose go through `_abandonSocket`, which
records them as expected. Same guard on `onerror`.

### 2. Superseded sockets were left open, and still routed

`_connect()` assigned `_ws = web.WebSocket(...)` without closing the previous
one. The browser keeps an open socket alive whether or not anything references
it, so it stayed connected, kept its server-side query set, and kept delivering
`Transition`s into `_handleMessage` — which dispatches on `queryId`/`requestId`
alone and cannot tell which connection a message came from. Since
`_querySetVersion` restarts at 0 on every open, those id spaces eventually
collide and one subscriber is fed another's rows.

**Fix:** `_connect()` abandons the outgoing socket before replacing it, and
`onmessage` ignores anything arriving on a socket that is no longer `_ws`.

### 3. `reconnect()` built a connection the backoff loop then replaced

It closed the socket and connected immediately, but left any already-queued
`_reconnectTimer` running. That timer fired a second later and replaced the
socket the call had just built — one requested reconnect, two connections, the
second arriving after `reconnect()` had already returned its verdict.

This is what made health probes unreliable rather than merely slow. A probe is a
one-shot `query()`, which registers on whichever socket is current and waits for
a `Transition`; every probe issued during the churn was stranded on an abandoned
socket and could only fail by timeout — sending the caller straight back into
another reconnect.

**Fix:** cancel the pending timer first, and close through `_abandonSocket`.

### 4. Query ids outlived the connection that owned them — the actual 1011

Found in the deployment's own logs, and this is the one that made a single
hangup unrecoverable rather than merely annoying:

```
ERROR common::errors: Nonexistent query id: 176
ERROR common::errors: Nonexistent query id: 188
ERROR common::errors: Nonexistent query id: 201
WARN  common::errors: WebSocket protocol error: Connection reset ...
```

117 of them in three hours, one every ~15 seconds, the id climbing steadily and
resetting to a low number exactly when the client reconnected.

A query id means nothing to the server except within the connection that
`Add`ed it. `_unsubscribe` sent a `Remove` for whatever was in `_subscriptions`,
with no notion of which socket that id came from — so after any reconnect, every
cancelled subscription and every completed one-shot query retracted an id the
new connection had never registered. The server treats that as a protocol error
and can close the socket over it, which strands everything in flight, which
orphans more ids, which produces more bogus `Remove`s.

That is the loop. It is why the client burned through ten reconnect attempts
instead of succeeding on the first: each "recovery" immediately re-armed the
fault that had killed the previous connection.

**Fix:** a `_connectionGeneration` counter, bumped on every `onopen`. Each
`_WebSubscription` records the generation it was registered on; `_unsubscribe`
drops the record locally rather than sending a `Remove` when they disagree, and
`_replaySubscriptions` re-stamps what it re-registers. One-shot `query()` now
carries its name and args too, so a query whose socket died is re-asked on the
new connection instead of hanging until `operationTimeout` — which matters
because the app's health probe *is* a one-shot query, and a probe that can only
fail by timeout makes a healthy server look permanently unreachable.

### 5. A reconnected client never re-registered its query set

`onopen` resets `_querySetVersion` to 0 because a new connection genuinely
starts with an empty query set — but nothing replayed the subscriptions into it.
After any reconnect the client held a map full of subscriptions the server had
never been told about: `isConnected` true, callbacks intact, and nothing ever
arriving again.

This is the one with teeth, because it is silent. It is why the app carries
`ChatRepository.resubscribe()` at all, and why a stuck send could not clear: the
`messages:list` echo that was supposed to reconcile the optimistic bubble was
never coming.

**Fix:** `_WebSubscription` now remembers its `name`/`args`, and
`_replaySubscriptions()` re-adds the live set as one batched `ModifyQuerySet` on
every open. Query ids are safe to reuse — `_queryIdCounter` is deliberately not
reset on open, so each id stays unique within the client and still matches the
`_subscriptions` key its updates dispatch through.

The app-side `resubscribe()` is kept as a belt: it also re-runs `attach()` and
re-opens the active room, which repairs app-level state this cannot see.

## Deliberately not changed: the web client gives up after 10 attempts

`_maxReconnectAttempts = 10`, after which `_scheduleReconnect` logs "Max
reconnection attempts reached" and stops — permanently. Nothing inside the
client ever reconnects again.

Left alone, because the app already covers it: `ConvexBackend.reconnect()` calls
into here at most once per 12s for as long as `ConnectionHealth` keeps failing
probes, and `reconnect()` resets `_reconnectAttempts` to 0. So the recovery
ceiling is the app's loop, which does not give up, rather than this counter.

Worth knowing that the native path has no equivalent cliff: convex-rs runs an
uncapped `loop` with backoff capped at 15s (`client/worker.rs:90`), resets on
success, and resends queries and mutations after every reconnect. What it cannot
do is notice a socket that never closed — see below.

## Native: a real reconnect

Files: **`rust/src/lib.rs`**, plus `forceReconnect` shims in
`lib/src/impl/convex_client_interface.dart`, `convex_client_native.dart`,
`convex_client_web.dart` and `lib/src/convex_client.dart`.

### Why

A resumed phone very often holds a socket that is open and dead: the NAT binding
expired or the interface changed while the app was suspended, and nothing was
sent to find out. convex-rs detects this only in `web_socket_manager.rs`:

```rust
_ = self.ping_ticker.tick().fuse() => {
    if Instant::now() - internal.last_server_response > SERVER_INACTIVITY_THRESHOLD {
        anyhow::bail!("InactiveServer");
    }
},
```

Two properties of that make it useless on a phone. It only *checks* — it never
sends a ping, so it is waiting on server traffic that a black-holed socket will
never deliver. And `Instant` is monotonic, which does not advance while the
device sleeps, so the 30s countdown effectively restarts at resume rather than
having elapsed during the night.

Meanwhile a one-shot `query` in convex-rs is `subscribe().next()`
(`client/mod.rs:234`), so on a dead socket it parks instead of failing. Every
probe cost its full timeout and reported nothing. The app had no lever: the
client lived in a `OnceCell` and exposes no close, reconnect or dispose, so
`convex_client_native.dart`'s `reconnect()` could only re-run `healthCheckQuery`
and report the result — a health check wearing a reconnect's name.

### What changed

- **`client: OnceCell<ConvexClient>` → `Arc<RwLock<Option<ConvexClient>>>`**,
  with a `build_lock` serialising builds and a `generation` counter. Dropping
  the last `ConvexClient` clone aborts its worker (`ConvexClient::drop` →
  `Arc::try_unwrap(listen_handle).abort()`), which drops the
  `WebSocketManager`, whose `Drop` aborts the socket worker and closes the
  stream. That drop is the only way to close this socket.
- **`force_reconnect()`** does exactly that, then rebuilds. It returns as soon
  as the new socket worker is spawned — *not* once connected, since `build()`
  does not await the handshake. The caller must verify with a round-trip.
- **Builds are spawned on the struct's own runtime.** `build()` calls bare
  `tokio::spawn` internally, so this pins the client worker and socket worker to
  a runtime we control, which is what makes abort-on-drop deterministic. The
  runtime itself is never dropped — only the client in the slot is replaced.
- **`SubscriptionHandle::cancel` no longer `unwrap()`s.** The receiver lives in
  the per-subscription task, which exits the moment the client's stream ends —
  i.e. on every rebuild. A Dart-side `cancel()` after that (any screen disposing
  after a reconnect) sent on a closed channel and panicked across FFI.
- **The state channel went from 10 slots to 64.** Every emitter uses `try_send`,
  so a full channel drops state changes silently, and the Dart side caches the
  last value it saw as `isConnected` — a dropped `Connected` left the client
  reporting `connecting` forever while queries worked fine.
- **`set_auth_with_refresh` no longer captures a `ConvexClient`** for the life
  of its loop. One such capture would have kept every torn-down socket alive
  forever, since the worker abort needs the *last* clone to go.
- **`query`/`mutation`/`action` are bounded by `RUST_OP_TIMEOUT` (20s)**,
  deliberately longer than `ConvexConfig.operationTimeout` so Dart still wins
  normally. Dart's `.timeout()` does not cancel the future underneath it, so
  without this an op parked on a dead socket held a clone and deferred the abort.
- **`subscribe` is bounded by the same `RUST_OP_TIMEOUT`** (2026-10-18, the
  Wi-Fi → cellular call hang). convex-rs answers a subscribe only after its
  socket worker has accepted the `ModifyQuerySet`, and the socket worker does
  not read its queue while it sits in `connect_async`, which has no timeout
  (DNS on a dying interface, a SYN into a dead route, a TLS handshake whose
  path vanished: the OS TCP timeout or longer). Every subscribe issued in that
  window parked with it, and the Dart side has no timeout on subscribe, so
  whatever awaited `ConvexBackend.subscribe` (call signaling included) never
  finished starting. Now it errors after 20s; `SubscriptionRegistry` re-binds
  failed entries on the next verified reconnect. The Dart side needs no
  codegen for this — no signature changed, and the FRB content hash is a
  generated constant on both sides, not a hash of this file at load time.

### Upstream convex-rs: take 0.10.3+ (applied: the lock is on 0.10.4, commit bc10b8da)

Before that commit `rust/Cargo.lock` pinned **convex 0.10.2**. `Cargo.toml` says `"0.10"`, so the
pin is the lockfile alone. 0.10.3 (2026-02-13) fixes a reconnect defect that
matches the handover hang exactly, and 0.10.4 (2026-04-10) a subscription
memory leak (convex-rs#15):

> Reproduces the bug where repeated reconnection attempts accumulate stale
> messages in the outgoing queue, causing the server to reject messages with
> "Base version 0 passed up doesn't match the current version 1".

In 0.10.2, `resend_ongoing_queries_mutations` APPENDS the restart messages to
`outgoing_message_queue` without clearing it. When a reconnect attempt fails
mid-drain (the norm on a network that is still coming up), the leftovers —
and every `ModifyQuerySet` issued while disconnected, which the app's own
health probes produce (each probe is a subscribe + unsubscribe) — go out
first on the next socket with stale `base_version`s. The server rejects them
and closes the socket, which is another failed attempt, during which the
probes add more. It does not converge until the app tears the client down.

The upgrade does not touch any patch here: every patch lives in
`rust/src/lib.rs`, `cargokit/` and the Dart shims, and lib.rs uses only
`ConvexClientBuilder::{new, with_client_id, with_on_state_change, build}` and
`ConvexClient::{subscribe, query, mutation, action, set_auth}`, all unchanged.
Verified with `cargo check` on a copy (rustc 1.94; 0.10.4 needs ≥ 1.85). It
also moves `tokio-tungstenite`/`tungstenite` 0.26 → 0.28 and `imbl` 5 → 7.

```sh
cd third_party/convex_flutter/rust && cargo update -p convex --precise 0.10.4
# then a clean native build (cargokit rebuilds on the lockfile change)
```

What upstream still does NOT fix, as of 0.10.4 (`web_socket_manager.rs` is
byte-identical to 0.10.2): no connect/handshake timeout, and no
client-initiated ping — inactivity is only detected after 30s of server
silence on a monotonic clock. Both are covered app-side by
`ConnectionHealth` (rebuild on a settled network change; probe + rebuild
escalation) and by the subscribe bound above.

Subscriptions do **not** survive a native rebuild — the fresh client starts with
an empty query set. `ConvexBackend`'s `SubscriptionRegistry` re-registers them;
Rust cannot, because it does not own the Dart callbacks. On web they *do*
survive (`_replaySubscriptions` in `onopen`), which is why
`ConvexBackend._rebuildOrphansSubscriptions` is native-only.

### After editing `rust/src/lib.rs`

Re-run codegen (command at the top of this file) and then **`flutter clean` plus
a full native rebuild**. Adding a `pub` method shifts every FRB dispatch index
after it and changes `rustContentHash`. Against a stale `.a`/`.so` that either
throws at `RustLib.init()` or, worse, silently dispatches one function into
another.

## Upgrading

`pubspec.yaml` pins the override to this directory, so `flutter pub upgrade`
cannot pull these fixes out from under the app — but it also means a
`convex_flutter` bump is a manual job. Re-apply these against the new version,
or drop the override if upstream has fixed them. Check specifically whether
`onclose`/`onmessage` still ignore which socket an event came from, and whether
`onopen` replays the query set.

Getting this wrong fails quietly: the app reports itself connected and simply
stops receiving.

## macOS: the deployment target and proc-macros

`flutter build macos` / the macOS archive failed in the Rust step with
`error[E0463]: can't find crate for 'zerofrom_derive'` (and `tokio_macros`),
from a clean cache, while iOS built the same crate fine.

Cause: Xcode exports `MACOSX_DEPLOYMENT_TARGET=12.0` into the script phase,
cargokit passes the environment to cargo, and on macOS the target
(`aarch64-apple-darwin`) is the host — so the variable also applies to the
host-side proc-macro dylibs. With rustc 1.94 on macOS 27 any value above 11.0
produces proc-macros rustc then cannot load. Reproduced outside Xcode:
`MACOSX_DEPLOYMENT_TARGET=12.0 cargo build --target aarch64-apple-darwin`
fails, `11.0` or unset succeeds. iOS never hits it: its target is not the host.

Fix (`cargokit/build_pod.sh`): unset `MACOSX_DEPLOYMENT_TARGET` for
`PLATFORM_NAME=macosx`. rustc's defaults (11.0 arm64, 10.12 x86_64) are below
the app's 12.0, which links without complaint. Revisit if the app's macOS
deployment target ever drops below 11.0, or once rustc no longer breaks.

## Android: Gradle 9 removed `Project.exec`

`cargokit/gradle/plugin.gradle` runs cargo through an injected `ExecOperations`
instead. Same commands and environment.
It also compiles against SDK 36 (was 33): AGP 9 checks AAR metadata on libraries.

## E2EE bridge (mh_crypto)

What (docs/design/e2ee.html section 5): `third_party/mh_crypto` (OpenMLS, HPKE,
AES-GCM media, SQLite keystore) is linked into this crate so there is ONE
cdylib/staticlib per platform and one Cargokit pipeline. Dart reaches it through
frb; `lib/e2ee/e2ee.dart` in the app is the only caller.

Files:

- `rust/Cargo.toml`: `mh_crypto = { path = "../../mh_crypto" }`. No version
  conflicts: base64 0.21 (convex) and 0.22 (mh_crypto), thiserror 1 and 2, aes /
  sha2 / hmac / rand_core in two majors each all coexist; rusqlite 0.37 `bundled`
  is only pulled by mh_crypto. `Cargo.lock` grew (~2000 lines, additive).
  mh_crypto needs rustc >= 1.91.
- `rust/src/api_e2ee.rs` (+ `mod api_e2ee;` in `rust/src/lib.rs`): the frb
  surface. Plain `pub fn`s (frb worker pool, a Future in Dart, never the UI
  isolate), an opaque `E2eeEngine` (Dart name `E2EeEngine`), mirrored plain
  structs (mh_crypto types are never exposed), epochs/lengths as `i64`, errors
  as anyhow. Everything is prefixed `E2ee` / `e2ee_` (Dart `e2EeXxx`). When
  mh_crypto gains an API, add the wrapper here and regenerate.
- Generated: `lib/src/rust/api_e2ee.dart` plus the usual `frb_generated.*`. The
  Convex client bindings are unchanged (only ids and the content hash moved).
- `lib/convex_flutter.dart` exports `api_e2ee.dart` and `ensureRustLibInitialized`
  (`lib/src/rust_init.dart`, a guarded, race-safe `RustLib.init`; `RustLib.instance`
  is @internal so the app cannot call it directly).
- Hardware AES: aes 0.8 / polyval 0.6 (under aes-gcm 0.10, used for media and
  sealing) only use the ARMv8 crypto extensions with
  `--cfg aes_armv8 --cfg polyval_armv8` (aes 0.9 detects at runtime). Two places,
  keep in sync: `rust/.cargo/config.toml` (read ONLY when cargo runs with cwd in
  `rust/`: host checks, CI) and `cargokit/build_tool/lib/src/builder.dart`
  (`_buildEnvironment` appends the flags to `CARGO_ENCODED_RUSTFLAGS` for every
  `aarch64*` target). Cargokit runs cargo from another cwd with `--manifest-path`,
  so it does NOT read the crate's `.cargo/config.toml`, and on Android its
  `CARGO_ENCODED_RUSTFLAGS` would override a config file anyway. Side effect: a
  user `RUSTFLAGS` env var is ignored for aarch64 builds (encoded flags win).

Re-apply after a convex_flutter upgrade: copy `rust/src/api_e2ee.rs` and
`rust/.cargo/`, re-add the Cargo.toml dependency and `mod api_e2ee;`, re-apply the
`builder.dart` hunk and the two `convex_flutter.dart` exports plus `rust_init.dart`,
then `flutter_rust_bridge_codegen generate` (2.11.1) and `flutter clean`.

Measured (host aarch64-apple-darwin, release, fat LTO): libconvex_flutter.dylib
2.58 MB -> 6.80 MB (+4.2 MB, mostly OpenMLS + rusqlite/SQLite + PQ suite).
