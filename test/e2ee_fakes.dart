import 'dart:math';
import 'dart:typed_data';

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
  final groups = <String, ({int epoch, List<List<int>> sigs})>{};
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
    groups[hexOf(groupId)] = (epoch: 0, sigs: [self]);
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
    final g = groups[hexOf(groupId)]!;
    groups[hexOf(groupId)] = (epoch: g.epoch, sigs: [...g.sigs, ...keyPackages]);
    return E2eeCommit(
      commit: Uint8List.fromList([6]),
      welcome: Uint8List.fromList([2, 2]),
      epochBefore: 0,
    );
  }

  @override
  Future<int> mergePendingCommit(Uint8List groupId) async {
    _hit('mergePendingCommit');
    final g = groups[hexOf(groupId)]!;
    groups[hexOf(groupId)] = (epoch: g.epoch + 1, sigs: g.sigs);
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
        E2eeMember(
          leafIndex: i,
          userId: 'u',
          deviceSigPub: Uint8List.fromList(g.sigs[i]),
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
  int staleOnce = 0;
  int groupEpoch = 1;
  int pendingRemovals = 0;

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
        E2eeClaim(deviceKeyId: d, status: 'ok', kp: Uint8List.fromList([2])),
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
  }) async {
    calls.add('createGroup');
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
          );
  }

  @override
  Future<E2eeWelcomePage> e2eeTakeWelcomes(String deviceId) async {
    calls.add('takeWelcomes');
    return const E2eeWelcomePage(welcomes: [], more: false);
  }

  @override
  Future<E2eeCommitPage?> e2eeFetchCommits(String groupId, int fromEpoch) async {
    calls.add('fetchCommits');
    return null;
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
  }) async {
    calls.add('sendEncrypted');
    if (staleOnce > 0) {
      staleOnce--;
      throw Exception('E2EE_EPOCH_STALE');
    }
    final err = sendError;
    if (err != null) throw err;
    sent.add({'ct': ct, 'epoch': epoch, 'clientId': clientId, 'group': mlsGroupId});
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

