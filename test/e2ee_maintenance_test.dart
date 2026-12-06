import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart';
import 'package:monkeyhub/e2ee/e2ee_wire.dart';

import 'e2ee_fakes.dart';

/// docs/design/e2ee.html 8.5, 8.6, 8.9: committing flagged removals, adding
/// devices a group lacks, the epoch race, incoming commit order, being
/// removed, and the send retry, against the fake engine and backend.

E2eeDeviceRow _device(String id, int sig) => E2eeDeviceRow(
      deviceKeyId: id,
      deviceId: id,
      sigPublic: Uint8List.fromList([sig]),
      hpkePublic: Uint8List(1),
      credential: Uint8List(1),
    );

Future<void> _send(E2eeService s, String id) => s.sendText(
      roomId: 'r1',
      payload: E2eePayload(text: id),
      clientId: id,
    );

void main() {
  test('predictAddedLeaves: removals free leaves, adds take the lowest', () {
    expect(predictAddedLeaves([0, 1, 2], [], 2), [3, 4]);
    expect(predictAddedLeaves([0, 1, 2], [1], 2), [1, 3]);
    expect(predictAddedLeaves([0], [], 3), [1, 2, 3]);
    expect(predictAddedLeaves([0, 1, 2, 3], [0, 2], 1), [0]);
  });

  test('group creation posts the GroupInfo and merges only after acceptance', () async {
    final (e, a, _) = await readyDm();
    expect(e.calls.indexOf('addMembers') < e.calls.indexOf('mergePendingCommit'), isTrue);
    expect(a.calls.indexOf('createGroup') < a.calls.length, isTrue);
    expect(e.calls, isNot(contains('exportGroupInfo')));
    expect(e.groups.values.single.epoch, 1);
  });

  group('removals', () {
    test('a flagged removal is committed before the send, then the message goes', () async {
      final (e, a, s) = await readyDm();
      // The peer's second device is in the group, then gets revoked.
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      // Put the group in the state "3 leaves": add the device first.
      await _send(s, 'warm'); // membership check adds dk_peer2 (leaf 2)
      expect(a.commits.single['adds'], ['dk_peer2@2']);
      a.commits.clear();
      e.calls.clear();
      // Revoke it: it leaves the live list and the server flags leaf 2.
      a.extraPeerDevices.clear();
      a.pendingRemovals = 1;
      a.pendingLeafIndexes = [2];
      final before = a.sent.where((m) => m.containsKey('ct')).length;
      // A new session: the first service's cached ref predates the flag.
      await _send(makeService(e, a), 'after');
      expect(a.commits.single['removes'], [2]);
      expect(a.commits.single['adds'], isEmpty);
      expect(a.commits.single['welcomes'], isEmpty);
      expect(e.lastChange!.removes, [2]);
      // commit -> merge -> encrypt -> send, in that order
      expect(e.calls, containsAllInOrder(['changeMembers', 'mergePendingCommit', 'encrypt']));
      expect(a.sent.where((m) => m.containsKey('ct')).length, before + 1);
      expect(a.calls.lastIndexOf('commit') < a.calls.lastIndexOf('sendEncrypted'), isTrue);
    });

    test('with nothing resolvable the send is still refused', () async {
      final (_, a, s) = await readyDm();
      a.pendingRemovals = 1; // flagged, but no leaf we hold matches
      a.pendingLeafIndexes = [9];
      await expectLater(
        () => _send(s, 'x'),
        throwsA(isA<E2eeSendException>().having((x) => x.code, 'code', 'removalsPending')),
      );
      expect(a.commits, isEmpty);
      expect(a.sent.where((m) => m.containsKey('ct')), isEmpty);
    });
  });

  group('add device', () {
    test('a live keyed device with no leaf is claimed and added with a welcome', () async {
      final (e, a, s) = await readyDm();
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      await _send(s, 'hi');
      expect(a.calls, contains('claimKeyPackages'));
      final c = a.commits.single;
      expect(c['adds'], ['dk_peer2@2']);
      expect(c['welcomes'], ['dk_peer2']);
      expect(c['removes'], isEmpty);
      expect(c['sender'], 'dk_me');
      expect(e.groups.values.single.epoch, 2);
      expect(e.groups.values.single.sigs.length, 3);
    });

    test('a device whose key packages ran out is left for later, not an error', () async {
      final (_, a, s) = await readyDm();
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      a.unclaimable.add('dk_peer2');
      await _send(s, 'hi');
      expect(a.commits, isEmpty);
      expect(a.sent.where((m) => m.containsKey('ct')).length, 1);
    });

    test('the membership check is throttled, not run on every send', () async {
      var t = 0;
      final e = FakeE2ee();
      final a = FakeE2eeApi();
      final s = E2eeService(
        e2ee: e,
        api: a,
        plain: makeService(e, a).plain,
        userId: () => 'me',
        deviceId: () async => 'dev',
        peerOf: (_) => 'peer',
        enabled: () => true,
        supported: () => true,
        nowMs: () => t,
      );
      await s.prepareRoom('r1');
      await _send(s, 'zero'); // the first send checks once
      t += 1000;
      a.calls.clear();
      await _send(s, 'one');
      await _send(s, 'two');
      expect(a.calls.where((c) => c == 'getAccountKeys'), isEmpty);
      t += E2eeService.membershipCheckEveryMs + 1;
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      await _send(s, 'three');
      expect(a.calls.where((c) => c == 'getAccountKeys').length, 1);
      expect(a.commits.single['adds'], ['dk_peer2@2']);
    });
  });

  test('removal and add are ONE commit', () async {
    final (e, a, s) = await readyDm();
    a.extraPeerDevices.add(_device('dk_peer2', 3));
    await _send(s, 'warm'); // leaves: me 0, peer 1, peer2 2
    a.commits.clear();
    // peer2 is revoked and a new device appears in the same breath.
    a.extraPeerDevices
      ..clear()
      ..add(_device('dk_peer3', 4));
    a.pendingRemovals = 1;
    a.pendingLeafIndexes = [2];
    await _send(makeService(e, a), 'next');
    final c = a.commits.single;
    expect(c['removes'], [2]);
    expect(c['adds'], ['dk_peer3@2']); // takes the leaf the removal freed
    expect(c['welcomes'], ['dk_peer3']);
    expect(e.groups.values.single.sigs[2], [4]);
  });

  group('epoch race', () {
    test('rejected: discard, fetch the winner commit, retry once, succeed', () async {
      final (e, a, s) = await readyDm();
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      final claimsBefore = a.calls.where((c) => c == 'claimKeyPackages').length;
      a.commitStale = 1;
      // The fake server lets someone else's commit win epoch 1 -> 2 first.
      await _send(s, 'hi');
      expect(e.calls, containsAllInOrder(['changeMembers', 'discardPendingCommit', 'processCommit', 'changeMembers', 'mergePendingCommit']));
      expect(e.applied, [2]);
      expect(a.calls.where((c) => c == 'commit').length, 2);
      expect(a.commits.single['epoch'], 2);
      // One claim only: the claimed package survived the lost race.
      expect(a.calls.where((c) => c == 'claimKeyPackages').length, claimsBefore + 1);
      expect(a.sent.where((m) => m.containsKey('ct')).length, 1);
    });

    test('rejected twice: discarded both times, the send still goes (adds are best effort)', () async {
      final (e, a, s) = await readyDm();
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      a.commitStale = 5;
      await _send(s, 'hi');
      expect(e.pending, isEmpty);
      expect(e.calls.where((c) => c == 'discardPendingCommit').length, 2);
      expect(a.commits, isEmpty);
      expect(e.groups.values.single.sigs.length, 2);
    });

    test('another failure also discards, never merges', () async {
      final (e, a, s) = await readyDm();
      final merges = e.calls.where((c) => c == 'mergePendingCommit').length;
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      a.commitError = Exception('E2EE_FORBIDDEN');
      await _send(s, 'hi');
      expect(e.pending, isEmpty);
      expect(e.calls.where((c) => c == 'mergePendingCommit').length, merges);
    });

    test('a failing REMOVAL commit blocks the send: discarded, nothing sent', () async {
      final (e, a, s) = await readyDm();
      a.pendingRemovals = 1;
      a.pendingLeafIndexes = [1];
      a.commitError = Exception('E2EE_FORBIDDEN');
      await expectLater(
        () => _send(s, 'hi'),
        throwsA(isA<E2eeSendException>().having((x) => x.code, 'code', 'removalsPending')),
      );
      expect(e.pending, isEmpty);
      expect(a.sent.where((m) => m.containsKey('ct')), isEmpty);
    });
  });

  group('incoming commits', () {
    test('applied in epoch order on a gap, once each', () async {
      final (e, a, s) = await readyDm();
      a.commitLog
        ..add(E2eeCommitRow(epoch: 4, commit: FakeE2ee.commitFor(4)))
        ..add(E2eeCommitRow(epoch: 2, commit: FakeE2ee.commitFor(2)))
        ..add(E2eeCommitRow(epoch: 3, commit: FakeE2ee.commitFor(3)));
      a.groupEpoch = 4;
      await _send(s, 'hi');
      expect(e.applied, [2, 3, 4]);
      expect(a.sent.where((m) => m.containsKey('ct')).single['epoch'], 4);
    });

    test('a hole in the page stops at the last contiguous commit', () async {
      final (e, a, s) = await readyDm();
      a.commitLog
        ..add(E2eeCommitRow(epoch: 2, commit: FakeE2ee.commitFor(2)))
        ..add(E2eeCommitRow(epoch: 4, commit: FakeE2ee.commitFor(4)));
      a.groupEpoch = 4;
      await s.prepareRoom('r1'); // cached; nothing happens
      try {
        await _send(s, 'hi');
      } catch (_) {}
      expect(e.applied, [2]);
    });

    test('a commit that removes this device drops the group and stops', () async {
      final (e, a, s) = await readyDm();
      a.commitLog
        ..add(E2eeCommitRow(epoch: 2, commit: FakeE2ee.commitFor(2)))
        ..add(E2eeCommitRow(epoch: 3, commit: FakeE2ee.commitFor(3)));
      a.groupEpoch = 3;
      e.selfRemovedAt.add(2);
      await expectLater(
        () => _send(s, 'hi'),
        throwsA(isA<E2eeSendException>().having((x) => x.code, 'code', 'noGroup')),
      );
      expect(e.applied, [2]); // epoch 3 was never applied
      expect(e.groups, isEmpty);
      expect(a.sent.where((m) => m.containsKey('ct')), isEmpty);
    });
  });

  group('send retry', () {
    test('the server says removals pending: maintain, then send once more', () async {
      final (e, a, s) = await readyDm();
      // Our ref says clean, the server disagrees at send time.
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      await _send(s, 'warm');
      a.commits.clear();
      a.extraPeerDevices.clear();
      final real = a.pendingLeafIndexes;
      expect(real, isEmpty);
      // Flag leaf 2 AFTER the cached ref (pendingRemovals 0) was read.
      a.sendError = Exception('E2EE_REMOVALS_PENDING');
      a.onSendError = () {
        a.pendingRemovals = 1;
        a.pendingLeafIndexes = [2];
        a.sendError = null;
      };
      final sentBefore = a.sent.where((m) => m.containsKey('ct')).length;
      await _send(s, 'late');
      expect(a.commits.single['removes'], [2]);
      expect(a.calls.where((c) => c == 'sendEncrypted').length, greaterThanOrEqualTo(3));
      expect(a.sent.where((m) => m.containsKey('ct')).length, sentBefore + 1);
      expect(e.calls, contains('changeMembers'));
    });

    test('still pending after maintenance: one retry only, then the error', () async {
      final (_, a, s) = await readyDm();
      a.sendError = Exception('E2EE_REMOVALS_PENDING');
      await expectLater(
        () => _send(s, 'x'),
        throwsA(isA<E2eeSendException>().having((x) => x.code, 'code', 'removalsPending')),
      );
      expect(a.calls.where((c) => c == 'sendEncrypted').length, 2);
    });
  });

  test('opening an encrypted room commits flagged removals without a send', () async {
    final (e, a, s) = await readyDm();
    // A fresh session on the same keystore: the room is already encrypted.
    a.eligibility = const E2eeDmEligibility(eligible: true, alreadyE2ee: true, hasGroup: true);
    a.pendingRemovals = 1;
    a.pendingLeafIndexes = [1];
    a.extraPeerDevices.add(_device('dk_peer2', 3));
    final s2 = makeService(e, a);
    expect(await s2.prepareRoom('r1'), E2eeRoomState.encrypted);
    final c = a.commits.single;
    expect(c['removes'], [1]);
    expect(c['adds'], ['dk_peer2@1']);
    expect(e.calls, contains('mergePendingCommit'));
    expect(a.sent.where((m) => m.containsKey('ct')), isEmpty);
    expect(s2.isE2eeRoom('r1'), isTrue);
  });

  test('concurrent callers share one maintenance run', () async {
    final (_, a, s) = await readyDm();
    a.extraPeerDevices.add(_device('dk_peer2', 3));
    await Future.wait([_send(s, 'a'), _send(s, 'b')]);
    expect(a.commits.length, 1);
  });
}
