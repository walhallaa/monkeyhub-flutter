import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/chat_api.dart';
import 'package:monkeyhub/e2ee/e2ee.dart';
import 'package:monkeyhub/e2ee/e2ee_plain_cache.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart';
import 'package:monkeyhub/e2ee/e2ee_wire.dart';

/// Fakes shared by the E2EE tests: a reversible "cipher" that never contains
/// the plaintext, an engine and a backend that record every call.

String hexOf(List<int> b) => b.map((x) => x.toRadixString(16)).join('.');

class FakeE2ee extends Fake implements E2ee {
  Object? unavailable;
  Uint8List? ask;
  Uint8List? credential;
  final calls = <String>[];
  /// `sigs[i]` is leaf i's device signature key, null for a blank leaf.
  final groups = <String, ({int epoch, List<List<int>?> sigs})>{};

  /// A commit this fake staged and has not merged or discarded yet.
  final pending = <String, ({List<int> removes, List<List<int>> adds, bool welcome})>{};

  /// Every `processCommit` the fake applied, as the epoch it produced.
  final applied = <int>[];

  /// Epochs whose commit `processCommit` cannot apply (corrupt or forked state).
  final brokenAt = <int>{};

  /// Throws from `externalJoin` (a GroupInfo that cannot be joined).
  Object? externalJoinError;

  /// Epochs for which `processCommit` reports `selfRemoved`.
  final selfRemovedAt = <int>{};

  final meta = <String, Uint8List>{};
  int decryptCalls = 0;

  static final self = Uint8List.fromList([1]);

  void _hit(String n) {
    calls.add(n);
    if (unavailable != null) throw unavailable!;
  }

  @override
  Future<E2eeDeviceKeys> ensureDeviceKeys() async {
    _hit('ensureDeviceKeys');
    return E2eeDeviceKeys(sigPub: self, hpkePub: Uint8List.fromList([9]));
  }

  @override
  Future<E2eeDeviceKeys> deviceKeys() async => ensureDeviceKeys();

  @override
  Future<Uint8List?> exportAsk() async {
    _hit('exportAsk');
    return ask;
  }

  @override
  Future<E2eeKeyPair> askGenerate() async {
    _hit('askGenerate');
    return E2eeKeyPair(
      secret: Uint8List.fromList([7, 7]),
      public: Uint8List.fromList([8, 8]),
    );
  }

  @override
  Future<Uint8List> setAsk(Uint8List askSecret) async {
    _hit('setAsk');
    ask = askSecret;
    return Uint8List.fromList([8, 8]);
  }

  @override
  Future<Uint8List?> ownCredential() async {
    _hit('ownCredential');
    return credential;
  }

  @override
  Future<Uint8List> issueOwnCredential({
    required String userId,
    required int createdAt,
  }) async {
    _hit('issueOwnCredential');
    return Uint8List.fromList([5, 5]);
  }

  @override
  Future<void> installCredential({
    required Uint8List credential,
    required Uint8List askPub,
  }) async {
    _hit('installCredential');
    this.credential = credential;
  }

  @override
  Future<List<E2eeKeyPackage>> generateKeyPackages({
    required int count,
    required int suite,
  }) async {
    _hit('generateKeyPackages');
    return [
      for (var i = 0; i < count; i++)
        E2eeKeyPackage(
          keyPackage: Uint8List.fromList([3, i]),
          hashRef: Uint8List(1),
          lastResort: false,
        ),
    ];
  }

  @override
  Future<E2eeKeyPackage> generateLastResortKeyPackage({required int suite}) async {
    _hit('generateLastResort');
    return E2eeKeyPackage(
      keyPackage: Uint8List.fromList([4]),
      hashRef: Uint8List(1),
      lastResort: true,
    );
  }

  @override
  Future<void> createGroup(Uint8List groupId, {required int suite}) async {
    _hit('createGroup');
    groups[hexOf(groupId)] = (epoch: 0, sigs: <List<int>?>[self]);
  }

  @override
  Future<void> deleteGroup(Uint8List groupId) async {
    _hit('deleteGroup');
    groups.remove(hexOf(groupId));
  }

  @override
  Future<E2eeCommit> addMembers({
    required Uint8List groupId,
    required List<Uint8List> keyPackages,
    required List<E2eePinnedAsk> pins,
  }) async {
    _hit('addMembers');
    return changeMembers(
      groupId: groupId,
      leafIndices: const [],
      keyPackages: keyPackages,
      pins: pins,
    );
  }

  @override
  Future<E2eeCommit> changeMembers({
    required Uint8List groupId,
    required List<int> leafIndices,
    required List<Uint8List> keyPackages,
    required List<E2eePinnedAsk> pins,
  }) async {
    _hit('changeMembers');
    final g = groups[hexOf(groupId)]!;
    pending[hexOf(groupId)] = (
      removes: leafIndices,
      adds: [for (final k in keyPackages) k.toList()],
      welcome: keyPackages.isNotEmpty,
    );
    lastChange = (removes: leafIndices, adds: keyPackages.length);
    return E2eeCommit(
      commit: Uint8List.fromList([6]),
      welcome: keyPackages.isEmpty ? null : Uint8List.fromList([2, 2]),
      epochBefore: g.epoch,
      groupInfo: Uint8List.fromList([1, 2, 3]),
    );
  }

  ({List<int> removes, int adds})? lastChange;

  /// The MLS id every external join of this fake lands in.
  static final externalGroupId = Uint8List.fromList([9, 9]);

  @override
  Future<E2eeExternalJoin> externalJoin({
    required Uint8List groupInfo,
    required List<E2eePinnedAsk> pins,
  }) async {
    _hit('externalJoin');
    final err = externalJoinError;
    if (err != null) throw err;
    final key = hexOf(externalGroupId);
    // Joined at the epoch of the GroupInfo; merged to the next one.
    groups[key] = (epoch: groupInfo[0], sigs: <List<int>?>[self, [2]]);
    pending[key] = (removes: const [], adds: const [], welcome: false);
    return E2eeExternalJoin(
      groupId: externalGroupId,
      commit: E2eeCommit(
        commit: Uint8List.fromList([7]),
        welcome: null,
        epochBefore: groupInfo[0],
        groupInfo: Uint8List.fromList([groupInfo[0] + 1]),
      ),
    );
  }

  @override
  Future<void> discardPendingCommit(Uint8List groupId) async {
    _hit('discardPendingCommit');
    pending.remove(hexOf(groupId));
  }

  @override
  Future<E2eeCommitApplied> processCommit({
    required Uint8List groupId,
    required Uint8List commit,
    required List<E2eePinnedAsk> pins,
  }) async {
    _hit('processCommit');
    // commit = [0xC0, newEpoch, selfRemoved]
    final g = groups[hexOf(groupId)]!;
    final next = commit[1];
    if (brokenAt.contains(next)) throw Exception('process commit: bad state');
    if (next != g.epoch + 1) throw Exception('commit out of order');
    groups[hexOf(groupId)] = (epoch: next, sigs: g.sigs);
    applied.add(next);
    return E2eeCommitApplied(
      newEpoch: next,
      added: const [],
      removed: const [],
      selfRemoved: selfRemovedAt.contains(next),
    );
  }

  static Uint8List commitFor(int epoch) => Uint8List.fromList([0xC0, epoch, 0]);

  @override
  Future<int> mergePendingCommit(Uint8List groupId) async {
    _hit('mergePendingCommit');
    final g = groups[hexOf(groupId)]!;
    final p = pending.remove(hexOf(groupId));
    final sigs = [...g.sigs];
    if (p != null) {
      for (final r in p.removes) {
        if (r < sigs.length) sigs[r] = null;
      }
      for (final a in p.adds) {
        final free = sigs.indexOf(null);
        if (free >= 0) {
          sigs[free] = a;
        } else {
          sigs.add(a);
        }
      }
    }
    groups[hexOf(groupId)] = (epoch: g.epoch + 1, sigs: sigs);
    return g.epoch + 1;
  }

  @override
  Future<Uint8List> exportGroupInfo(Uint8List groupId) async {
    _hit('exportGroupInfo');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<List<E2eeMember>> groupMembers(Uint8List groupId) async {
    final g = groups[hexOf(groupId)]!;
    return [
      for (var i = 0; i < g.sigs.length; i++)
        if (g.sigs[i] != null)
        E2eeMember(
          leafIndex: i,
          userId: 'u',
          deviceSigPub: Uint8List.fromList(g.sigs[i]!),
          deviceHpkePub: Uint8List(1),
          isSelf: i == 0,
        ),
    ];
  }

  @override
  Future<bool> groupExists(Uint8List groupId) async =>
      groups.containsKey(hexOf(groupId));

  @override
  Future<int> groupEpoch(Uint8List groupId) async => groups[hexOf(groupId)]!.epoch;

  @override
  Future<Uint8List?> metaGet(String name) async => meta[name];

  @override
  Future<void> metaPut(String name, Uint8List value) async => meta[name] = value;

  @override
  Future<E2eeEncrypted> encrypt({
    required Uint8List groupId,
    required Uint8List plaintext,
    String? historyMessageId,
  }) async {
    _hit('encrypt');
    return E2eeEncrypted(
      ciphertext: Uint8List.fromList([0xAA, 1, ...plaintext.map((x) => x ^ 0x5a)]),
      epoch: groups[hexOf(groupId)]!.epoch,
    );
  }

  // ---- media: a toy AEAD with the real blob geometry (8 byte header, 64 KiB
  // segments, 16 byte tags, last-segment flag) so truncation, a wrong key and
  // tampering are all detectable, without the native library. The "cipher" is
  // XOR with key[0], which is never 0, so the blob never contains the plaintext.
  static const _seg = 64 * 1024;
  int _keys = 0;
  int mediaEncrypts = 0;

  @override
  Future<Uint8List> mediaGenerateKey() async =>
      Uint8List.fromList([0x5b, for (var i = 1; i < 32; i++) (i + _keys++) & 0xff]);

  @override
  Future<E2eeMediaLayout> mediaLayout(int plainLen) async {
    final segs = plainLen == 0 ? 1 : (plainLen + _seg - 1) ~/ _seg;
    return E2eeMediaLayout(
      plainLen: plainLen,
      paddedLen: plainLen,
      segments: segs,
      cipherLen: 8 + plainLen + 16 * segs,
      headerLen: 8,
      fullSegmentCipherLen: _seg + 16,
    );
  }

  Uint8List _tag(Uint8List key, bool last) {
    final t = Uint8List.fromList(key.sublist(0, 16));
    if (last) t[0] ^= 1;
    return t;
  }

  @override
  Future<E2eeMediaEncrypted> mediaEncrypt({
    required Uint8List key,
    required Uint8List plaintext,
  }) async {
    mediaEncrypts++;
    final l = await mediaLayout(plaintext.length);
    final out = BytesBuilder()..add([1, 1, 2, 3, 4, 5, 6, 7]);
    for (var i = 0; i < l.segments; i++) {
      final a = i * _seg;
      final b = (a + _seg).clamp(0, plaintext.length);
      out.add([for (var j = a; j < b; j++) plaintext[j] ^ key[0]]);
      out.add(_tag(key, i + 1 == l.segments));
    }
    final blob = out.toBytes();
    return E2eeMediaEncrypted(
      blob: blob,
      info: E2eeMediaInfo(
        plainLen: plaintext.length,
        paddedLen: plaintext.length,
        cipherLen: blob.length,
        cipherSha256: Uint8List.fromList(sha256.convert(blob).bytes),
      ),
    );
  }

  @override
  Future<Uint8List> mediaDecryptSegment({
    required Uint8List key,
    required Uint8List header,
    required int plainLen,
    required int index,
    required Uint8List segmentCt,
  }) async {
    final l = await mediaLayout(plainLen);
    final want = _tag(key, index + 1 == l.segments);
    final body = segmentCt.sublist(0, segmentCt.length - 16);
    final tag = segmentCt.sublist(segmentCt.length - 16);
    for (var i = 0; i < 16; i++) {
      if (tag[i] != want[i]) throw Exception('media: segment authentication failed');
    }
    return Uint8List.fromList([for (final x in body) x ^ key[0]]);
  }

  @override
  Future<List<E2eeDecryptResult>> decryptBatch({
    required Uint8List groupId,
    required List<Uint8List> ciphertexts,
  }) async {
    _hit('decryptBatch');
    decryptCalls += ciphertexts.length;
    final known = groups.containsKey(hexOf(groupId));
    return [
      for (final c in ciphertexts)
        // Tag 1 is this device's own message: the engine cannot open it.
        if (!known || c.length < 2 || c[0] != 0xAA || c[1] == 1)
          const E2eeDecryptResult(error: 'cannot decrypt')
        else
          E2eeDecryptResult(
            ok: E2eeDecrypted(
              plaintext: Uint8List.fromList([for (final x in c.skip(2)) x ^ 0x5a]),
              senderUserId: 'peer',
              senderLeafIndex: 1,
              epoch: groups[hexOf(groupId)]!.epoch,
            ),
          ),
    ];
  }
}

class FakeE2eeApi extends Fake implements ChatApi {
  final calls = <String>[];
  Uint8List? askPublic;
  E2eeKeyPackageStatus? kpStatus;
  E2eeDmEligibility eligibility = const E2eeDmEligibility(
    eligible: true,
    alreadyE2ee: false,
    hasGroup: false,
  );
  E2eeGroupRef? groupRef;
  Object? createGroupError;
  final sent = <Map<String, Object?>>[];
  final upgraded = <String>[];
  final registrations = <List<({Uint8List kp, bool lastResort})>>[];
  Object? sendError;

  /// Runs once, when `sendError` is about to be thrown.
  void Function()? onSendError;
  int staleOnce = 0;
  int groupEpoch = 1;
  int pendingRemovals = 0;

  /// Leaves `pendingLeaves` reports (the server's flagged removals).
  List<int> pendingLeafIndexes = [];

  /// Extra live devices of the peer / of this account, beyond the two in `e2eeAccountKeys`.
  final extraPeerDevices = <E2eeDeviceRow>[];
  final extraMyDevices = <E2eeDeviceRow>[];

  /// Posted `e2ee.commit` calls.
  final commits = <Map<String, Object?>>[];

  /// Throws for the next N commits (use 'E2EE_EPOCH_STALE' for a lost race).
  int commitStale = 0;
  Object? commitError;

  /// Commits `fetchCommits` serves (all epochs; filtered by `fromEpoch`).
  final commitLog = <E2eeCommitRow>[];

  /// A device whose key packages ran out (claim says `none`).
  final unclaimable = <String>{};

  @override
  Future<Uint8List?> e2eeAccountAskPublic() async {
    calls.add('myAccount');
    return askPublic;
  }

  @override
  Future<void> e2eeCreateAccount(Uint8List askPublic) async {
    calls.add('createAccount');
    this.askPublic = askPublic;
  }

  @override
  Future<E2eeKeyPackageStatus?> e2eeKeyPackageStatus(String deviceId) async {
    calls.add('keyPackageStatus');
    return kpStatus;
  }

  @override
  Future<({String deviceKeyId, int remaining})> e2eeRegisterDevice({
    required String deviceId,
    required Uint8List sigPublic,
    required Uint8List hpkePublic,
    required Uint8List credential,
    required String platform,
    required List<({Uint8List kp, bool lastResort})> keyPackages,
  }) async {
    calls.add('registerDevice');
    registrations.add(keyPackages);
    return (deviceKeyId: 'dk_me', remaining: keyPackages.length);
  }

  @override
  Future<List<E2eeAccountKeys>> e2eeAccountKeys(
    List<String> userIds, {
    String? roomId,
  }) async {
    calls.add('getAccountKeys');
    return [
      E2eeAccountKeys(
        userId: 'me',
        askPublic: Uint8List.fromList([8, 8]),
        devices: [
          E2eeDeviceRow(
            deviceKeyId: 'dk_me',
            deviceId: 'dev',
            sigPublic: FakeE2ee.self,
            hpkePublic: Uint8List(1),
            credential: Uint8List(1),
          ),
          ...extraMyDevices,
        ],
      ),
      E2eeAccountKeys(
        userId: 'peer',
        askPublic: Uint8List.fromList([8, 9]),
        devices: [
          E2eeDeviceRow(
            deviceKeyId: 'dk_peer',
            deviceId: 'dev2',
            sigPublic: Uint8List.fromList([2]),
            hpkePublic: Uint8List(1),
            credential: Uint8List(1),
          ),
          ...extraPeerDevices,
        ],
      ),
    ];
  }

  @override
  Future<List<E2eeClaim>> e2eeClaimKeyPackages(
    List<String> deviceKeyIds, {
    String? roomId,
  }) async {
    calls.add('claimKeyPackages');
    return [
      for (final d in deviceKeyIds)
        if (unclaimable.contains(d))
          E2eeClaim(deviceKeyId: d, status: 'none')
        else
          // The fake key package IS the device's signature key (see FakeE2ee).
          E2eeClaim(deviceKeyId: d, status: 'ok', kp: _sigOf(d)),
    ];
  }

  @override
  Future<E2eeGroupRef> e2eeCreateGroup({
    required String roomId,
    required int suite,
    required String senderDeviceKeyId,
    required Uint8List groupInfo,
    required Uint8List commit,
    required List<({String deviceKeyId, int leafIndex})> leaves,
    required List<({String targetDeviceKeyId, Uint8List welcome})> welcomes,
    String? replaces,
  }) async {
    calls.add('createGroup');
    if (replaces != null) sent.add({'replaces': replaces});
    final err = createGroupError;
    if (err != null) throw err;
    sent.add({'createGroupLeaves': leaves.length, 'welcomes': welcomes.length});
    groupRef = E2eeGroupRef(groupId: 'g1', epoch: 1);
    return groupRef!;
  }

  @override
  Future<E2eeGroupRef?> e2eeGroupFor(String roomId) async {
    calls.add('groupFor');
    final r = groupRef;
    return r == null
        ? null
        : E2eeGroupRef(
            groupId: r.groupId,
            epoch: groupEpoch,
            pendingRemovals: pendingRemovals,
            needsAdds: needsAdds,
          );
  }

  /// What `groupFor` reports as `needsAdds` (null: the server did not say).
  bool? needsAdds;

  /// Posted external joins; `groupInfoFor` serves the stored GroupInfo.
  final externalJoins = <Map<String, Object?>>[];
  Object? externalJoinError;
  bool noGroupInfo = false;

  @override
  Future<({int epoch, Uint8List groupInfo})?> e2eeGetGroupInfo(
    String groupId,
  ) async {
    calls.add('getGroupInfo');
    if (noGroupInfo) return null;
    return (epoch: groupEpoch, groupInfo: Uint8List.fromList([groupEpoch]));
  }

  @override
  Future<int> e2eeExternalJoin({
    required String groupId,
    required int epoch,
    required String deviceKeyId,
    required Uint8List commit,
    required Uint8List groupInfo,
    required int leafIndex,
    int? removeLeafIndex,
    bool resync = false,
  }) async {
    calls.add('externalJoin');
    final err = externalJoinError;
    if (err != null) throw err;
    if (epoch != groupEpoch) throw Exception('E2EE_EPOCH_STALE');
    externalJoins.add({
      'epoch': epoch,
      'leaf': leafIndex,
      'remove': removeLeafIndex,
      'resync': resync,
    });
    groupEpoch++;
    return groupEpoch;
  }

  @override
  Future<E2eeWelcomePage> e2eeTakeWelcomes(String deviceId) async {
    calls.add('takeWelcomes');
    return const E2eeWelcomePage(welcomes: [], more: false);
  }

  @override
  Future<E2eeCommitPage?> e2eeFetchCommits(String groupId, int fromEpoch) async {
    calls.add('fetchCommits');
    if (commitLog.isEmpty) return null;
    return E2eeCommitPage(
      groupEpoch: groupEpoch,
      more: false,
      commits: [for (final c in commitLog) if (c.epoch > fromEpoch) c],
    );
  }

  Uint8List _sigOf(String deviceKeyId) {
    if (deviceKeyId == 'dk_me') return FakeE2ee.self;
    if (deviceKeyId == 'dk_peer') return Uint8List.fromList([2]);
    for (final d in [...extraPeerDevices, ...extraMyDevices]) {
      if (d.deviceKeyId == deviceKeyId) return d.sigPublic;
    }
    return Uint8List.fromList([2]);
  }

  @override
  Future<({int epoch, List<int> leafIndexes})?> e2eePendingLeaves(
    String groupId,
  ) async {
    calls.add('pendingLeaves');
    return (epoch: groupEpoch, leafIndexes: pendingLeafIndexes);
  }

  @override
  Future<int> e2eeCommit({
    required String groupId,
    required int epoch,
    required String senderDeviceKeyId,
    required Uint8List commit,
    required Uint8List groupInfo,
    required List<({String deviceKeyId, int leafIndex})> addLeaves,
    required List<int> removeLeafIndexes,
    required List<({String targetDeviceKeyId, Uint8List welcome})> welcomes,
  }) async {
    calls.add('commit');
    if (commitStale > 0) {
      commitStale--;
      // Someone else's commit won this epoch meanwhile.
      groupEpoch++;
      commitLog.add(E2eeCommitRow(
        epoch: groupEpoch,
        commit: FakeE2ee.commitFor(groupEpoch),
      ));
      throw Exception('E2EE_EPOCH_STALE');
    }
    final err = commitError;
    if (err != null) throw err;
    if (epoch != groupEpoch) throw Exception('E2EE_EPOCH_STALE');
    commits.add({
      'epoch': epoch,
      'adds': [for (final l in addLeaves) '${l.deviceKeyId}@${l.leafIndex}'],
      'removes': removeLeafIndexes,
      'welcomes': [for (final w in welcomes) w.targetDeviceKeyId],
      'sender': senderDeviceKeyId,
    });
    groupEpoch++;
    if (removeLeafIndexes.isNotEmpty) {
      pendingRemovals = 0;
      pendingLeafIndexes = [];
    }
    return groupEpoch;
  }

  @override
  Future<E2eeDmEligibility> e2eeDmEligibility(String roomId) async {
    calls.add('dmEligibility');
    return eligibility;
  }

  @override
  Future<void> e2eeUpgradeRoom(String roomId) async {
    calls.add('upgradeRoom');
    upgraded.add(roomId);
  }

  @override
  Future<String> e2eeSend({
    required String roomId,
    required Uint8List ct,
    required String mlsGroupId,
    required int epoch,
    String type = 'text',
    String? clientId,
    String? replyToId,
    List<String> mentionedUserIds = const [],
    bool hasLink = false,
    String? mediaStorageId,
    String? posterStorageId,
    int? fileSize,
    String? albumId,
    String? stickerId,
  }) async {
    calls.add('sendEncrypted');
    if (staleOnce > 0) {
      staleOnce--;
      throw Exception('E2EE_EPOCH_STALE');
    }
    final err = sendError;
    if (err != null) {
      final h = onSendError;
      onSendError = null;
      h?.call();
      throw err;
    }
    sent.add({
      'ct': ct,
      'epoch': epoch,
      'clientId': clientId,
      'group': mlsGroupId,
      'type': type,
      'mediaStorageId': mediaStorageId,
      'posterStorageId': posterStorageId,
      'fileSize': fileSize,
      'albumId': albumId,
      'stickerId': stickerId,
    });
    return 'msg_${sent.length}';
  }
}

E2eeService makeService(
  FakeE2ee e,
  FakeE2eeApi a, {
  bool enabled = true,
  MemoryPlainCache? cache,
}) =>
    E2eeService(
      e2ee: e,
      api: a,
      plain: cache ?? MemoryPlainCache(),
      userId: () => 'me',
      deviceId: () async => 'dev',
      peerOf: (_) => 'peer',
      enabled: () => enabled,
      supported: () => true,
      platform: 'test',
      random: Random(1),
    );

Map<String, dynamic> ctRow(
  Uint8List ct, {
  String id = 'm1',
  String? clientId,
  int at = 1,
}) =>
    {
      '_id': id,
      'roomId': 'r1',
      'userId': 'peer',
      'content': '',
      'type': 'text',
      'createdAt': at,
      'e2ee': 1,
      'mlsGroupId': 'g1',
      'epoch': 1,
      'ct': E2eeWire.bytes(ct),
      'clientId': ?clientId,
    };

Uint8List makeCt(String text, {int tag = 2}) => Uint8List.fromList([
      0xAA,
      tag,
      ...E2eePayload(text: text).encode().map((x) => x ^ 0x5a),
    ]);

/// A service that already holds the DM's group (as the creator).
Future<(FakeE2ee, FakeE2eeApi, E2eeService)> readyDm() async {
  final e = FakeE2ee();
  final a = FakeE2eeApi();
  final s = makeService(e, a);
  final state = await s.prepareRoom('r1');
  expect(state, E2eeRoomState.encrypted);
  return (e, a, s);
}

