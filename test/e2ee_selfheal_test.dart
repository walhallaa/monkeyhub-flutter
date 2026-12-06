import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart';
import 'package:monkeyhub/e2ee/e2ee_wire.dart';

import 'e2ee_fakes.dart';

/// docs/design/e2ee.html 8.9: a device whose group state is broken rejoins by
/// external commit, falls back to a group reset, and is throttled; the
/// server's `needsAdds` signal drives device adds.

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

/// The server moved to epoch 2 with a commit this device cannot apply.
void _breakAtEpoch2(FakeE2ee e, FakeE2eeApi a) {
  a.commitLog.add(E2eeCommitRow(epoch: 2, commit: FakeE2ee.commitFor(2)));
  a.groupEpoch = 2;
  e.brokenAt.add(2);
}

void main() {
  group('self-heal', () {
    test('a commit that cannot be applied: external commit, then the send goes', () async {
      final (e, a, s) = await readyDm();
      _breakAtEpoch2(e, a);
      a.calls.clear();
      await _send(s, 'hi');
      final join = a.externalJoins.single;
      expect(join['epoch'], 2);
      expect(join['remove'], 0); // the old own leaf, read before the old state was dropped
      expect(join['resync'], isFalse);
      expect(e.calls, contains('externalJoin'));
      // Only the rejoined group is left; it sent at the epoch after the join.
      expect(e.groups.keys, [hexOf(FakeE2ee.externalGroupId)]);
      expect(a.sent.where((m) => m.containsKey('ct')).single['epoch'], 3);
      expect(a.calls, isNot(contains('createGroup')));
    });

    test('a rejected external commit deletes the half-made group and resets the group', () async {
      final (e, a, s) = await readyDm();
      _breakAtEpoch2(e, a);
      a.externalJoinError = Exception('E2EE_FORBIDDEN');
      a.calls.clear();
      await _send(s, 'hi');
      expect(a.externalJoins, isEmpty);
      expect(a.calls, contains('createGroup'));
      expect(a.sent.any((m) => m['replaces'] == 'g1'), isTrue);
      // The fresh group is the only one kept; the failed join left nothing behind.
      expect(e.groups.keys, isNot(contains(hexOf(FakeE2ee.externalGroupId))));
      expect(e.groups.length, 1);
      expect(a.sent.where((m) => m.containsKey('ct')).length, 1);
    });

    test('an external join that cannot be built also falls back to the reset', () async {
      final (e, a, s) = await readyDm();
      _breakAtEpoch2(e, a);
      e.externalJoinError = Exception('bad GroupInfo');
      await _send(s, 'hi');
      expect(a.calls, contains('createGroup'));
      expect(a.externalJoins, isEmpty);
    });

    test('a group that stays broken is retried at most once per window', () async {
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
      _breakAtEpoch2(e, a);
      a.noGroupInfo = true; // join impossible
      a.createGroupError = Exception('E2EE_GROUP_EXISTS'); // reset refused too
      a.calls.clear();
      for (var i = 0; i < 3; i++) {
        try {
          await _send(s, 'm$i');
        } catch (_) {}
      }
      expect(a.calls.where((c) => c == 'getGroupInfo').length, 1);
      t += E2eeService.healEveryMs + 1;
      try {
        await _send(s, 'later');
      } catch (_) {}
      expect(a.calls.where((c) => c == 'getGroupInfo').length, 2);
    });
  });

  group('needsAdds', () {
    test('true: devices are added right away, no throttle in the way', () async {
      final (_, a, s) = await readyDm();
      // Opening the room just ran a check (nothing missing): the old 5 minute
      // throttle would hide the new device.
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      a.needsAdds = true;
      await _send(s, 'one');
      expect(a.commits.single['adds'], ['dk_peer2@2']);
    });

    test('false: no account-keys read at all, even past the throttle', () async {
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
      a.needsAdds = false;
      t += E2eeService.membershipCheckEveryMs + 1;
      a.calls.clear();
      await _send(s, 'hi');
      expect(a.calls, isNot(contains('getAccountKeys')));
      expect(a.commits, isEmpty);
    });

    test('true but nobody can be added: the check backs off instead of repeating', () async {
      final (_, a, s) = await readyDm();
      a.extraPeerDevices.add(_device('dk_peer2', 3));
      a.unclaimable.add('dk_peer2');
      a.needsAdds = true;
      await _send(s, 'one');
      a.calls.clear();
      await _send(s, 'two');
      await _send(s, 'three');
      expect(a.calls.where((c) => c == 'getAccountKeys'), isEmpty);
      expect(a.commits, isEmpty);
    });
  });
}
