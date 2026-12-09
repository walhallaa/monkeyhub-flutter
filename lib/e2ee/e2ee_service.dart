import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../backend/chat_api.dart';
import 'e2ee.dart';
import 'e2ee_identity.dart';
import 'e2ee_media.dart';
import 'e2ee_plain_cache.dart';
import 'e2ee_safety.dart';
import 'e2ee_wire.dart';
import 'e2ee_int.dart';

part 'e2ee_maintenance.dart';

/// Where this device stands (docs/design/e2ee.html 8.1).
enum E2eeStatus {
  /// Setting off, platform unsupported, or nothing started yet.
  idle,
  starting,

  /// Device keys registered, key packages stocked: this device can encrypt.
  ready,

  /// The account already has a signing key and this device lacks its secret.
  /// Nothing is registered, nothing crashes; [E2eeService.identity] offers the
  /// way out (phrase restore, device link, reset), then [E2eeService.resumeAfterIdentity].
  needsLink,

  /// This install cannot keep a keystore (no App Group, web, ...): quietly
  /// "no E2EE on this device"; rooms stay plaintext.
  noKeys,

  /// A transient failure; the next call tries again.
  failed,
}

/// What [E2eeService.prepareRoom] decided for a DM.
enum E2eeRoomState {
  /// Not encrypted and not going to be (feature off, not a DM, ineligible).
  plain,

  /// Encrypted: sends must go through [E2eeService.sendText].
  encrypted,

  /// Could be encrypted but is not yet (a device on either side has no keys,
  /// the other side's welcome has not arrived). Sends stay plaintext.
  waiting,
}

/// Why an encrypted send could not be made. Never retried as plaintext.
class E2eeSendException implements Exception {
  const E2eeSendException(this.code);
  final String code;
  @override
  String toString() => 'E2eeSendException($code)';
}

/// End-to-end encryption orchestration for the app (phase 1, encrypted DMs).
///
/// Everything here sits behind `SettingsStore.encryptedDms` ([enabled]) and
/// [supported]; with either off, no method makes a Convex call or touches the
/// keystore. All crypto is the [E2ee] facade (Rust worker threads). Convex
/// calls are [ChatApi]'s `e2ee*` methods. Welcomes and commits are fetched
/// lazily (room open, push, epoch gap), never from a subscription (design 16).
class E2eeService extends ChangeNotifier {
  E2eeService({
    required this.e2ee,
    required this.api,
    required this.plain,
    required this.userId,
    required this.deviceId,
    required this.peerOf,
    bool Function()? enabled,
    bool Function()? supported,
    this.platform = 'unknown',
    int Function()? nowMs,
    Random? random,
  })  : _enabled = enabled ?? (() => true),
        _supported = supported ?? (() => E2ee.isSupported),
        _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
        _random = random ?? Random.secure();

  final E2ee e2ee;
  final ChatApi api;
  final E2eePlainCache plain;

  /// The signed-in account id, or null.
  final String? Function() userId;

  /// This install's id (`DeviceIdentity.ensure`).
  final Future<String> Function() deviceId;

  /// The other member of a DM, or null when unknown.
  final String? Function(String roomId) peerOf;
  final String platform;
  final bool Function() _enabled;
  final bool Function() _supported;
  final int Function() _nowMs;
  final Random _random;

  /// The classic suite MLS_128_DHKEMX25519_AES128GCM_SHA256_Ed25519 (design 24).
  static const suite = 1;
  static const keyPackageTarget = 100;
  static const refillBelow = 20;
  static const _maxPendingWelcomes = 50;
  static const _welcomesMeta = 'app.pendingWelcomes.v1';
  static String _groupMeta(String convexId) => 'app.group.$convexId';

  E2eeStatus _status = E2eeStatus.idle;
  E2eeStatus get status => _status;

  /// True when the feature is on and this platform can run it.
  bool get active => _enabled() && _supported();

  String? _deviceKeyId;
  Future<void>? _starting;

  /// Safety numbers, verification and the key-change notice (design 4.2, 15).
  late final E2eeSafety safety = E2eeSafety(e2ee: e2ee, nowMs: _nowMs);

  /// The DM's other person and the safety number with them, or null when
  /// either of you has no account key yet (or the server will not show it).
  /// Looking pins the peer's key like any other sight of it.
  Future<({String peerId, String number})?> safetyNumber(String roomId) async {
    final me = userId();
    final peer = peerOf(roomId);
    if (me == null || peer == null || !active) return null;
    final keys = await api.e2eeAccountKeys([me, peer], roomId: roomId);
    final mine = keys.where((k) => k.userId == me).firstOrNull?.askPublic;
    final theirs = keys.where((k) => k.userId == peer).firstOrNull?.askPublic;
    if (mine == null || theirs == null) return null;
    await safety.observe(peer, theirs);
    // A changed key re-pinned just now: show the number for the pinned key.
    final pinned = await safety.pinnedAsk(peer) ?? theirs;
    return (
      peerId: peer,
      number: E2eeSafety.number(
        myId: me,
        myAsk: mine,
        peerId: peer,
        peerAsk: pinned,
      ),
    );
  }

  /// Test seam: set before the first use of [identity].
  @visibleForTesting
  E2eeArchiveCrypto? archiveCryptoOverride;

  /// Recovery and device link for the account signing key (e2ee_identity.dart).
  late final E2eeIdentity identity = E2eeIdentity(
    e2ee: e2ee,
    api: api,
    userId: userId,
    onAdopted: resumeAfterIdentity,
    crypto: archiveCryptoOverride,
    random: _random,
    nowMs: _nowMs,
    deviceInfo: platform,
  );

  /// A key was installed (restore, link, reset): leave `needsLink` and run first
  /// run again, which now finds the secret and registers the device.
  Future<void> resumeAfterIdentity() async {
    if (_status == E2eeStatus.needsLink || _status == E2eeStatus.failed) {
      _setStatus(E2eeStatus.idle);
    }
    await ensureReady();
  }

  final Set<String> _e2eeRooms = {};
  bool isE2eeRoom(String roomId) => _e2eeRooms.contains(roomId);

  /// A row with `e2ee: 1` was seen: the room is encrypted whatever else we know.
  void markE2eeRoom(String roomId) => _e2eeRooms.add(roomId);

  // ---- first run (8.1) --------------------------------------------------

  /// Post-frame, coalesced: device keys, ASK, credential, registration, refill.
  /// Safe to call as often as you like; safe when off (does nothing).
  Future<void> ensureReady() {
    if (!active) return Future.value();
    if (_status == E2eeStatus.ready ||
        _status == E2eeStatus.needsLink ||
        _status == E2eeStatus.noKeys) {
      return Future.value();
    }
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<void> _start() async {
    _setStatus(E2eeStatus.starting);
    E2eeIdentity.active = identity;
    try {
      final me = userId();
      if (me == null) {
        _setStatus(E2eeStatus.idle);
        return;
      }
      final keys = await e2ee.ensureDeviceKeys();

      // The account signing key.
      var serverAsk = await api.e2eeAccountAskPublic();
      final localSecret = await e2ee.exportAsk();
      Uint8List askPub;
      if (serverAsk == null) {
        if (localSecret != null) {
          // A first run that stopped between "stored" and "uploaded".
          askPub = await e2ee.setAsk(localSecret);
        } else {
          final pair = await e2ee.askGenerate();
          askPub = await e2ee.setAsk(pair.secret);
        }
        try {
          await api.e2eeCreateAccount(askPub);
          // The archive key is born with the ASK (design 14), so every link and
          // every recovery carries it.
          try {
            await identity.provisionArchiveKey();
          } catch (e) {
            debugPrint('E2ee archive key deferred: $e'); // made lazily at backup
          }
        } catch (e) {
          if (!e.toString().contains('E2EE_ACCOUNT_EXISTS')) rethrow;
          serverAsk = await api.e2eeAccountAskPublic();
          if (serverAsk == null || !_same(serverAsk, askPub)) {
            _setStatus(E2eeStatus.needsLink);
            return;
          }
        }
      } else {
        if (localSecret == null) {
          _setStatus(E2eeStatus.needsLink);
          return;
        }
        askPub = await e2ee.setAsk(localSecret);
        if (!_same(askPub, serverAsk)) {
          _setStatus(E2eeStatus.needsLink);
          return;
        }
      }

      // The credential, signed by the ASK (this is the first device, or a
      // device that holds the secret).
      var credential = await e2ee.ownCredential();
      if (credential == null) {
        credential = await e2ee.issueOwnCredential(
          userId: me,
          createdAt: _nowMs(),
        );
        await e2ee.installCredential(credential: credential, askPub: askPub);
      }

      // Registration, or a refill when the stock is low.
      final did = await deviceId();
      final status = await api.e2eeKeyPackageStatus(did);
      if (status == null) {
        await _register(did, keys, credential, regular: keyPackageTarget);
      } else {
        _deviceKeyId = status.deviceKeyId;
        if (status.remaining < refillBelow || !status.hasLastResort) {
          await _register(
            did,
            keys,
            credential,
            regular: max(0, keyPackageTarget - status.remaining),
            lastResort: !status.hasLastResort,
          );
        }
      }
      _setStatus(E2eeStatus.ready);
    } on E2eeUnavailableException {
      _setStatus(E2eeStatus.noKeys);
    } on E2eeUnsupportedException {
      _setStatus(E2eeStatus.noKeys);
    } catch (e) {
      debugPrint('E2ee start failed: $e');
      _setStatus(E2eeStatus.failed);
    }
  }

  Future<void> _register(
    String did,
    E2eeDeviceKeys keys,
    Uint8List credential, {
    required int regular,
    bool lastResort = true,
  }) async {
    final packages = <({Uint8List kp, bool lastResort})>[];
    if (regular > 0) {
      for (final k in await e2ee.generateKeyPackages(count: regular, suite: suite)) {
        packages.add((kp: k.keyPackage, lastResort: false));
      }
    }
    if (lastResort) {
      final k = await e2ee.generateLastResortKeyPackage(suite: suite);
      packages.add((kp: k.keyPackage, lastResort: true));
    }
    final res = await api.e2eeRegisterDevice(
      deviceId: did,
      sigPublic: keys.sigPub,
      hpkePublic: keys.hpkePub,
      credential: credential,
      platform: platform,
      keyPackages: packages,
    );
    _deviceKeyId = res.deviceKeyId;
  }

  /// A cheap top-up check, for after claims drained the stock. Coalesced with
  /// [ensureReady]; does nothing unless the device is ready.
  Future<void> refillIfLow() async {
    if (!active || _status != E2eeStatus.ready) return;
    try {
      final did = await deviceId();
      final st = await api.e2eeKeyPackageStatus(did);
      final keys = await e2ee.deviceKeys();
      final cred = await e2ee.ownCredential();
      if (st == null || cred == null) return;
      if (st.remaining < refillBelow) {
        await _register(
          did,
          keys,
          cred,
          regular: keyPackageTarget - st.remaining,
          lastResort: false,
        );
      }
    } catch (e) {
      debugPrint('E2ee refill failed: $e');
    }
  }

  void _setStatus(E2eeStatus s) {
    if (_status == s) return;
    _status = s;
    notifyListeners();
  }

  // ---- DM upgrade (8.3) -------------------------------------------------

  final Map<String, Future<E2eeRoomState>> _prepared = {};
  final Map<String, int> _preparedAt = {};
  static const _retryAfterMs = 5 * 60 * 1000;

  /// Decides, once per room per session (and again after a few minutes while it
  /// is only "waiting"), whether [roomId] is encrypted, and upgrades an
  /// eligible DM: create the MLS group, then `upgradeRoom`. Never throws.
  Future<E2eeRoomState> prepareRoom(String roomId) {
    if (!active) return Future.value(E2eeRoomState.plain);
    if (_e2eeRooms.contains(roomId)) {
      return _prepared[roomId] ??= _prepare(roomId);
    }
    final at = _preparedAt[roomId];
    final cached = _prepared[roomId];
    if (cached != null && at != null && _nowMs() - at < _retryAfterMs) {
      return cached;
    }
    _preparedAt[roomId] = _nowMs();
    return _prepared[roomId] = _prepare(roomId);
  }

  Future<E2eeRoomState> _prepare(String roomId) async {
    try {
      await ensureReady();
      if (_status != E2eeStatus.ready) return E2eeRoomState.plain;
      final elig = await api.e2eeDmEligibility(roomId);
      if (elig.alreadyE2ee) {
        _e2eeRooms.add(roomId);
        await _ensureLocalGroup(roomId);
        // Opening the room is a maintenance moment (design 8.6): commit
        // flagged removals, add devices the group lacks. Best effort.
        try {
          await _maintainRoom(roomId, freshRef: _refs.containsKey(roomId));
        } catch (e) {
          debugPrint('E2ee room-open maintenance failed: $e');
        }
        return E2eeRoomState.encrypted;
      }
      if (!elig.eligible) {
        return elig.reason == 'unkeyed_devices'
            ? E2eeRoomState.waiting
            : E2eeRoomState.plain;
      }
      final peer = peerOf(roomId);
      if (peer == null) return E2eeRoomState.plain;
      if (!elig.hasGroup) {
        if (!await _createDmGroup(roomId, peer)) return E2eeRoomState.waiting;
      } else {
        // The other side (or an earlier attempt of ours) made the group.
        await _ensureLocalGroup(roomId);
        final ref = await api.e2eeGroupFor(roomId);
        if (ref == null || await _mlsId(ref.groupId) == null) {
          return E2eeRoomState.waiting;
        }
      }
      try {
        await api.e2eeUpgradeRoom(roomId);
      } catch (e) {
        final t = e.toString();
        if (t.contains('E2EE_LEAVES_MISSING') ||
            t.contains('E2EE_NOT_ELIGIBLE') ||
            t.contains('E2EE_NO_GROUP')) {
          return E2eeRoomState.waiting;
        }
        rethrow;
      }
      _e2eeRooms.add(roomId);
      notifyListeners();
      return E2eeRoomState.encrypted;
    } catch (e) {
      debugPrint('E2ee prepareRoom failed: $e');
      // A transient failure is not a verdict: ask again next time.
      _prepared.remove(roomId);
      return E2eeRoomState.plain;
    }
  }

  List<E2eePinnedAsk> _pins(List<E2eeAccountKeys> keys) {
    // First sight pins the key; a different one later raises the DM notice.
    for (final k in keys) {
      final a = k.askPublic;
      if (a != null && k.userId != userId()) {
        unawaited(
          safety
              .observe(k.userId, a)
              .then((_) => null, onError: (_) => null),
        );
      }
    }
    return _pinsOf(keys);
  }

  List<E2eePinnedAsk> _pinsOf(List<E2eeAccountKeys> keys) => [
        for (final k in keys)
          if (k.askPublic != null)
            E2eePinnedAsk(userId: k.userId, askPub: k.askPublic!),
      ];

  /// Creates the DM's MLS group with every live device of both people.
  /// Returns false (nothing left behind locally) when it cannot be done now.
  Future<bool> _createDmGroup(String roomId, String peer, {String? replaces}) async {
    final me = userId();
    final mine = _deviceKeyId;
    if (me == null || mine == null) return false;
    final keys = await api.e2eeAccountKeys([me, peer], roomId: roomId);
    if (keys.length < 2 || keys.any((k) => k.forbidden || k.askPublic == null)) {
      return false;
    }
    final pins = _pins(keys);
    final all = [for (final k in keys) ...k.devices];
    if (!all.any((d) => d.deviceKeyId == mine)) return false;
    final targets = [for (final d in all) if (d.deviceKeyId != mine) d];
    if (targets.isEmpty) return false;

    final claims = await api.e2eeClaimKeyPackages(
      [for (final d in targets) d.deviceKeyId],
      roomId: roomId,
    );
    unawaited(refillIfLow());
    final byDevice = {for (final c in claims) c.deviceKeyId: c};
    final kps = <Uint8List>[];
    for (final d in targets) {
      final c = byDevice[d.deviceKeyId];
      if (c == null || !c.usable) return false;
      kps.add(c.kp!);
    }

    final mlsId = Uint8List.fromList(
      List<int>.generate(16, (_) => _random.nextInt(256)),
    );
    await e2ee.createGroup(mlsId, suite: suite);
    var posted = false;
    try {
      final commit = await e2ee.addMembers(
        groupId: mlsId,
        keyPackages: kps,
        pins: pins,
      );
      final welcome = commit.welcome;
      if (welcome == null) throw StateError('commit carries no welcome');
      final info = commit.groupInfo;
      if (info == null) throw StateError('commit carries no GroupInfo');
      // Stage, post, merge: the commit carries the GroupInfo of the epoch it
      // creates, so it is merged only once the server accepted it. Our own
      // device is leaf 0, the others take the next free leaves in order.
      final leafOf = <String, int>{mine: 0};
      final taken = predictAddedLeaves(const [0], const [], targets.length);
      for (var i = 0; i < targets.length; i++) {
        leafOf[targets[i].deviceKeyId] = taken[i];
      }
      final leaves = <({String deviceKeyId, int leafIndex})>[
        for (final d in all) (deviceKeyId: d.deviceKeyId, leafIndex: leafOf[d.deviceKeyId]!),
      ];
      final ref = await api.e2eeCreateGroup(
        roomId: roomId,
        suite: suite,
        senderDeviceKeyId: mine,
        groupInfo: info,
        commit: commit.commit,
        leaves: leaves,
        welcomes: [
          for (final d in targets)
            (targetDeviceKeyId: d.deviceKeyId, welcome: welcome),
        ],
        replaces: replaces,
      );
      posted = true;
      await e2ee.mergePendingCommit(mlsId);
      await _mapGroup(ref.groupId, mlsId);
      _refs.remove(roomId);
      return true;
    } catch (e) {
      debugPrint('E2ee createGroup rolled back: $e');
      if (!posted) {
        try {
          await e2ee.discardPendingCommit(mlsId);
        } catch (_) {}
      }
      try {
        await e2ee.deleteGroup(mlsId);
      } catch (_) {}
      if (e.toString().contains('E2EE_GROUP_EXISTS')) return false;
      rethrow;
    }
  }

  // ---- group id map, welcomes, commits (lazy) ---------------------------

  final Map<String, Uint8List> _groupIds = {};

  /// Room -> the maintenance run in flight (coalescing, e2ee_maintenance.dart).
  final Map<String, Future<bool>> _maintaining = {};

  /// Room -> when the live-device check last ran (throttle).
  final Map<String, int> _membershipCheckedAt = {};

  /// Room -> the self-heal run in flight (e2ee_maintenance.dart).
  final Map<String, Future<bool>> _healing = {};

  /// Room -> when self-heal last ran (success or not): a group that stays
  /// broken is retried at most once per [healEveryMs], never in a loop.
  final Map<String, int> _healedAt = {};
  static const healEveryMs = 10 * 60 * 1000;

  /// Room -> when a check last found devices it could not add (their key
  /// packages ran out). The server's `needsAdds` stays true meanwhile, so this
  /// throttles only that case; a fresh signal is otherwise always followed.
  final Map<String, int> _addsStuckAt = {};

  /// How often, at most, a room's devices are compared with its group leaves
  /// outside of a flagged removal (one `getAccountKeys` read per check).
  static const membershipCheckEveryMs = 5 * 60 * 1000;

  Future<void> _mapGroup(String convexId, Uint8List mlsId) async {
    _groupIds[convexId] = mlsId;
    await e2ee.metaPut(_groupMeta(convexId), mlsId);
  }

  Future<Uint8List?> _mlsId(String convexId) async {
    final hit = _groupIds[convexId];
    if (hit != null) return hit;
    final stored = await e2ee.metaGet(_groupMeta(convexId));
    if (stored == null) return null;
    if (!await e2ee.groupExists(stored)) return null;
    return _groupIds[convexId] = stored;
  }

  final List<({String groupId, Uint8List welcome})> _pendingWelcomes = [];
  bool _welcomesLoaded = false;

  Future<void> _loadPendingWelcomes() async {
    if (_welcomesLoaded) return;
    _welcomesLoaded = true;
    try {
      final raw = await e2ee.metaGet(_welcomesMeta);
      if (raw == null) return;
      final j = jsonDecode(utf8.decode(raw));
      if (j is List) {
        for (final e in j) {
          if (e is Map) {
            final w = E2eeWire.readBytes(e['w']);
            if (w != null) {
              _pendingWelcomes.add((groupId: e['g'].toString(), welcome: w));
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _savePendingWelcomes() => e2ee.metaPut(
        _welcomesMeta,
        Uint8List.fromList(utf8.encode(jsonEncode([
          for (final w in _pendingWelcomes)
            {'g': w.groupId, 'w': base64.encode(w.welcome)},
        ]))),
      );

  /// Takes this install's welcomes from the server (one mutation, consumed)
  /// and tries them against [pins]. A welcome that cannot be opened yet (it is
  /// for a room whose people we hold no pins for) stays queued in the keystore,
  /// because the server has already deleted it.
  Future<void> _processWelcomes(List<E2eePinnedAsk> pins) async {
    await _loadPendingWelcomes();
    final did = await deviceId();
    for (var i = 0; i < 5; i++) {
      final page = await api.e2eeTakeWelcomes(did);
      for (final w in page.welcomes) {
        if (_pendingWelcomes.length < _maxPendingWelcomes) {
          _pendingWelcomes.add((groupId: w.groupId, welcome: w.welcome));
        }
      }
      if (!page.more) break;
    }
    var changed = true; // the take itself may have queued some
    for (final w in List.of(_pendingWelcomes)) {
      try {
        final join = await e2ee.processWelcome(welcome: w.welcome, pins: pins);
        await _mapGroup(w.groupId, join.groupId);
        _pendingWelcomes.remove(w);
        _failed.clear();
        changed = true;
      } catch (e) {
        debugPrint('E2ee welcome not opened yet: $e');
      }
    }
    if (changed) await _savePendingWelcomes();
  }

  final Map<String, E2eeGroupRef> _refs = {};

  /// Opens welcomes and applies commits so this device holds [roomId]'s group
  /// at the server's epoch. Quiet when the group is not there for us (yet).
  Future<void> _ensureLocalGroup(String roomId) async {
    final me = userId();
    final peer = peerOf(roomId);
    if (me == null) return;
    final ref = await api.e2eeGroupFor(roomId);
    if (ref == null) return;
    _refs[roomId] = ref;
    var mls = await _mlsId(ref.groupId);
    if (mls == null) {
      if (peer == null) return;
      final keys = await api.e2eeAccountKeys([me, peer], roomId: roomId);
      await _processWelcomes(_pins(keys));
      mls = await _mlsId(ref.groupId);
      if (mls == null) return;
    }
    await _catchUp(roomId, ref.groupId, mls, ref.epoch);
  }

  /// Applies commits from the local epoch up to [target] (one ranged read).
  Future<void> _catchUp(
    String roomId,
    String convexId,
    Uint8List mls,
    int target,
  ) async {
    var local = await e2ee.groupEpoch(mls);
    if (local >= target) return;
    final me = userId();
    final peer = peerOf(roomId);
    if (me == null || peer == null) return;
    final keys = await api.e2eeAccountKeys([me, peer], roomId: roomId);
    final pins = _pins(keys);
    for (var round = 0; round < 5 && local < target; round++) {
      final page = await api.e2eeFetchCommits(convexId, local);
      if (page == null || page.commits.isEmpty) break;
      // Strictly in epoch order, each exactly one past the last: a hole means
      // the page is not contiguous, so stop and let the next read start there.
      final ordered = [...page.commits]..sort((a, b) => a.epoch.compareTo(b.epoch));
      var gap = false;
      for (final c in ordered) {
        if (c.epoch <= local) continue;
        if (c.epoch != local + 1) {
          gap = true;
          break;
        }
        final E2eeCommitApplied applied;
        try {
          applied = await e2ee.processCommit(
            groupId: mls,
            commit: c.commit,
            pins: pins,
          );
        } catch (e) {
          // Our state cannot take the server's commit (corrupt or forked):
          // rejoin by external commit, else reset the group (design 8.9).
          debugPrint('E2ee commit not applied, self-healing: $e');
          await _healRoom(roomId, convexId);
          return;
        }
        local = i64(applied.newEpoch);
        _failed.clear();
        if (applied.selfRemoved) {
          // This device lost its leaf: the group is dead here. Forget it; a
          // later welcome (another member re-adds a live device) revives it.
          try {
            await e2ee.deleteGroup(mls);
          } catch (e) {
            debugPrint('E2ee deleting a group we were removed from failed: $e');
          }
          _groupIds.remove(convexId);
          _refs.remove(roomId);
          return;
        }
      }
      if (gap || !page.more) break;
    }
  }

  // ---- send (8.5) -------------------------------------------------------

  Future<({String groupId, Uint8List mls})> _sendGroup(
    String roomId, {
    bool refresh = false,
  }) async {
    if (!active) throw const E2eeSendException('disabled');
    await ensureReady();
    if (_status != E2eeStatus.ready) throw const E2eeSendException('notReady');
    var ref = refresh ? null : _refs[roomId];
    var fetched = false;
    if (ref == null) {
      ref = await api.e2eeGroupFor(roomId);
      if (ref == null) throw const E2eeSendException('noGroup');
      _refs[roomId] = ref;
      fetched = true;
    }
    var mls = await _mlsId(ref.groupId);
    if (mls == null) {
      await _ensureLocalGroup(roomId);
      mls = await _mlsId(ref.groupId);
      if (mls == null) throw const E2eeSendException('noGroup');
    }
    await _catchUp(roomId, ref.groupId, mls, ref.epoch);
    // A commit may have removed this device: the group is gone from here.
    final live = await _mlsId(ref.groupId);
    if (live == null) throw const E2eeSendException('noGroup');
    mls = live;
    // The member who sends next commits the removals (design 8.5) and adds any
    // device the group lacks (e2ee_maintenance.dart). Without a flagged
    // removal this is best effort and throttled, so it never blocks a send.
    final membershipDue = _nowMs() - (_membershipCheckedAt[roomId] ?? -membershipCheckEveryMs) >=
        membershipCheckEveryMs;
    if (ref.pendingRemovals > 0 || ref.needsAdds == true || membershipDue) {
      try {
        await _maintainRoom(roomId, freshRef: fetched);
      } catch (e) {
        debugPrint('E2ee maintenance failed: $e');
        if (ref.pendingRemovals > 0) {
          throw const E2eeSendException('removalsPending');
        }
      }
      // A commit drops the cached ref (the epoch moved); no commit keeps the
      // one maintenance just read.
      final again = _refs[roomId] ?? await api.e2eeGroupFor(roomId);
      if (again == null) throw const E2eeSendException('noGroup');
      _refs[roomId] = again;
      if (again.pendingRemovals > 0) {
        throw const E2eeSendException('removalsPending');
      }
      final m2 = await _mlsId(again.groupId);
      if (m2 == null) throw const E2eeSendException('noGroup');
      return (groupId: again.groupId, mls: m2);
    }
    return (groupId: ref.groupId, mls: mls);
  }

  static bool _isStale(Object e) {
    final t = e.toString();
    return t.contains('E2EE_EPOCH_STALE');
  }

  /// Encrypts [payload] for [roomId] and posts it. Returns the message id.
  /// Never sends plaintext: every failure is an [E2eeSendException] or the
  /// transport's own error (which the caller may retry; a retry re-encrypts).
  ///
  /// Also the path for attachments (design 12): [type] is the row's kind hint,
  /// [mediaStorageId] / [posterStorageId] name already-uploaded CIPHERTEXT
  /// blobs (keys and metadata are inside [payload]), [fileSize] is the stored
  /// (padded) size the quota reads, [stickerId] a public pack sticker.
  Future<String> sendText({
    required String roomId,
    required E2eePayload payload,
    required String clientId,
    String? replyToId,
    List<String> mentionedUserIds = const [],
    bool hasLink = false,
    String type = 'text',
    String? mediaStorageId,
    String? posterStorageId,
    int? fileSize,
    String? albumId,
    String? stickerId,
  }) async {
    var maintained = false;
    for (var attempt = 0;; attempt++) {
      final g = await _sendGroup(roomId, refresh: attempt > 0);
      final enc = await e2ee.encrypt(
        groupId: g.mls,
        plaintext: payload.encode(),
      );
      // Before the post: the engine cannot decrypt its own message, so this is
      // the only copy of the text this device will ever have.
      await plain.load(roomId);
      plain.putByClient(
        roomId,
        clientId,
        E2eeWire.fingerprint(enc.ciphertext),
        payload.toJson(),
      );
      try {
        return await api.e2eeSend(
          roomId: roomId,
          ct: enc.ciphertext,
          mlsGroupId: g.groupId,
          epoch: i64(enc.epoch),
          clientId: clientId,
          replyToId: replyToId,
          mentionedUserIds: mentionedUserIds,
          hasLink: hasLink,
          type: type,
          mediaStorageId: mediaStorageId,
          posterStorageId: posterStorageId,
          fileSize: fileSize,
          albumId: albumId,
          stickerId: stickerId,
        );
      } catch (e) {
        if (attempt < 2 && _isStale(e)) {
          _refs.remove(roomId);
          continue;
        }
        if (e.toString().contains('E2EE_REMOVALS_PENDING')) {
          // The server flagged a removal after our ref was read: commit it
          // (and any missing device), then send once more.
          if (!maintained) {
            maintained = true;
            _refs.remove(roomId);
            try {
              await _maintainRoom(roomId, force: true);
              continue;
            } catch (m) {
              debugPrint('E2ee maintenance after removalsPending failed: $m');
            }
          }
          throw const E2eeSendException('removalsPending');
        }
        rethrow;
      }
    }
  }

  /// Encrypts one attachment (or a poster) under a fresh key, for upload. The
  /// returned blob is ciphertext only; the key goes inside the message ct.
  Future<SealedBlob> sealMedia(Uint8List plaintext) {
    if (!active) throw const E2eeSendException('disabled');
    return E2eeMedia.instance.seal(plaintext, engine: e2ee);
  }

  /// Edits an encrypted text message: a new ct on the same row. Returns the
  /// server's "OK" / "EDIT_WINDOW_EXPIRED".
  Future<String> editText({
    required String roomId,
    required String messageId,
    required E2eePayload payload,
  }) async {
    for (var attempt = 0;; attempt++) {
      final g = await _sendGroup(roomId, refresh: attempt > 0);
      final enc = await e2ee.encrypt(
        groupId: g.mls,
        plaintext: payload.encode(),
      );
      try {
        final res = await api.e2eeEdit(
          messageId: messageId,
          ct: enc.ciphertext,
          mlsGroupId: g.groupId,
          epoch: i64(enc.epoch),
        );
        if (res == 'OK') {
          await plain.load(roomId);
          plain.put(
            roomId,
            messageId,
            E2eeWire.fingerprint(enc.ciphertext),
            payload.toJson(),
          );
        }
        return res;
      } catch (e) {
        if (attempt == 0 && _isStale(e)) {
          _refs.remove(roomId);
          continue;
        }
        rethrow;
      }
    }
  }

  // ---- receive (8.5) ----------------------------------------------------

  final Set<String> _failed = {};

  static String _failKey(String id, String fp) => '$id|$fp';

  /// The decrypted payload for a row, from memory only.
  Map<String, dynamic>? cached(
    String roomId,
    String id,
    String? clientId,
    String fp,
  ) =>
      plain.get(roomId, id, clientId, fp);

  /// True once a decrypt of this exact ciphertext has failed (until the group's
  /// epoch moves, which clears the verdicts).
  bool hasFailed(String id, String fp) => _failed.contains(_failKey(id, fp));

  Future<void> _chain = Future.value();

  /// Decrypts every encrypted row in [rows] that the cache lacks: once per
  /// message id, one `decryptBatch` per group (oldest first, so ratchets move
  /// forward), results into [plain]. Serialised, so overlapping deliveries
  /// never decrypt the same message twice. Completes when done; the caller
  /// re-shapes its rows and notifies ONCE.
  Future<void> openRows(List<Map<String, dynamic>> rows) {
    if (!active) return Future.value();
    final next = _chain.then((_) => _openRows(rows)).catchError((Object e) {
      debugPrint('E2ee openRows failed: $e');
    });
    _chain = next;
    return next;
  }

  Future<void> _openRows(List<Map<String, dynamic>> rows) async {
    await ensureReady();
    if (_status != E2eeStatus.ready) return;
    final rooms = {for (final r in rows) if (r['e2ee'] == 1) r['roomId'].toString()};
    for (final r in rooms) {
      await plain.load(r);
      markE2eeRoom(r);
    }
    // group (convex id) -> rows still to decrypt
    final byGroup = <String, List<_Item>>{};
    for (final r in rows) {
      if (r['e2ee'] != 1) continue;
      final ct = E2eeWire.readBytes(r['ct']);
      final gid = r['mlsGroupId']?.toString();
      if (ct == null || gid == null) continue;
      final id = (r['_id'] ?? r['id']).toString();
      final roomId = r['roomId'].toString();
      final clientId = r['clientId'] as String?;
      final fp = E2eeWire.fingerprint(ct);
      if (plain.get(roomId, id, clientId, fp) != null) continue;
      if (_failed.contains(_failKey(id, fp))) continue;
      (byGroup[gid] ??= []).add(_Item(
        id: id,
        roomId: roomId,
        fp: fp,
        ct: ct,
        at: (r['createdAt'] as num?)?.toInt() ?? 0,
        epoch: (r['epoch'] as num?)?.toInt(),
      ));
    }
    for (final entry in byGroup.entries) {
      final items = entry.value..sort((a, b) => a.at.compareTo(b.at));
      var todo = items;
      for (var pass = 0; pass < 2 && todo.isNotEmpty; pass++) {
        Uint8List? mls = await _mlsId(entry.key);
        if (mls == null || pass == 1) {
          // Unknown group (a welcome we have not opened) or an epoch gap.
          try {
            await _ensureLocalGroupForRow(todo.first.roomId, entry.key);
          } catch (e) {
            debugPrint('E2ee catch-up failed: $e');
          }
          mls = await _mlsId(entry.key);
        }
        if (mls == null) break;
        final results = await e2ee.decryptBatch(
          groupId: mls,
          ciphertexts: [for (final i in todo) i.ct],
        );
        final failedNow = <_Item>[];
        for (var k = 0; k < todo.length; k++) {
          final ok = k < results.length ? results[k].ok : null;
          final payload =
              ok == null ? null : E2eePayload.tryDecode(ok.plaintext);
          if (payload == null) {
            failedNow.add(todo[k]);
          } else {
            plain.put(todo[k].roomId, todo[k].id, todo[k].fp, payload.toJson());
          }
        }
        todo = failedNow;
      }
      for (final i in todo) {
        _failed.add(_failKey(i.id, i.fp));
      }
      if (todo.isNotEmpty) await _suspectBroken(entry.key, todo);
    }
  }

  /// Rows that still fail after a catch-up and were sent at or after the epoch
  /// this device holds cannot be explained by "sent before I joined": the
  /// group state is broken. Heals in the background (the rows stay failed; the
  /// next ones decrypt) and nudges the UI when it worked.
  Future<void> _suspectBroken(String convexId, List<_Item> failed) async {
    try {
      final mls = await _mlsId(convexId);
      if (mls == null) return;
      final local = await e2ee.groupEpoch(mls);
      final bad = failed.where((i) => i.epoch != null && i.epoch! >= local);
      if (bad.isEmpty) return;
      final roomId = bad.first.roomId;
      unawaited(_healRoom(roomId, convexId).then((ok) {
        if (ok) notifyListeners();
      }));
    } catch (e) {
      debugPrint('E2ee broken-group check failed: $e');
    }
  }

  Future<void> _ensureLocalGroupForRow(String roomId, String convexId) async {
    final me = userId();
    if (me == null) return;
    final ref = await api.e2eeGroupFor(roomId);
    if (ref == null) return;
    _refs[roomId] = ref;
    var mls = await _mlsId(convexId);
    if (mls == null) {
      final peer = peerOf(roomId);
      if (peer == null) return;
      final keys = await api.e2eeAccountKeys([me, peer], roomId: roomId);
      await _processWelcomes(_pins(keys));
      mls = await _mlsId(convexId);
      if (mls == null) return;
    }
    await _catchUp(roomId, convexId, mls, ref.epoch);
  }

  /// Sign-out: forget this account's decrypted cache and in-memory state.
  Future<void> reset() async {
    // The scan screen reads this static to seal the key for a linking device;
    // after sign-out it must not hand out the departed account's identity.
    if (identical(E2eeIdentity.active, identity)) E2eeIdentity.active = null;
    _prepared.clear();
    _preparedAt.clear();
    _e2eeRooms.clear();
    _refs.clear();
    _groupIds.clear();
    _failed.clear();
    _pendingWelcomes.clear();
    _welcomesLoaded = false;
    _maintaining.clear();
    _membershipCheckedAt.clear();
    _healing.clear();
    _healedAt.clear();
    _addsStuckAt.clear();
    _deviceKeyId = null;
    _starting = null;
    _status = E2eeStatus.idle;
    E2eeMedia.instance.clear();
    await plain.clear();
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _Item {
  _Item({
    required this.id,
    required this.roomId,
    required this.fp,
    required this.ct,
    required this.at,
    this.epoch,
  });
  final int? epoch;
  final String id;
  final String roomId;
  final String fp;
  final Uint8List ct;
  final int at;
}
