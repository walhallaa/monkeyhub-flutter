import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/e2ee/e2ee.dart';
import 'package:monkeyhub/e2ee/e2ee_plain_cache.dart';
import 'package:monkeyhub/e2ee/e2ee_rows.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart';
import 'package:monkeyhub/e2ee/e2ee_wire.dart';

import 'e2ee_fakes.dart';

/// docs/design/e2ee.html 8.1, 8.3, 8.5: first run, refill, the DM upgrade, the
/// encrypted send and the once-only decrypt, against a fake engine and backend.

void main() {
  group('wire encoding', () {
    test('bytes travel as {"\$bytes": standard base64} and read back', () {
      final b = Uint8List.fromList([0, 1, 250, 255, 7]);
      final enc = E2eeWire.bytes(b);
      expect(enc, {r'$bytes': 'AAH6/wc='});
      // What convex_flutter's buildArgs does to an arg value.
      expect(jsonEncode(enc), r'{"$bytes":"AAH6/wc="}');
      expect(E2eeWire.readBytes(jsonDecode(jsonEncode(enc))), b);
    });

    test('reads a bare base64 string and an int list too, null otherwise', () {
      expect(E2eeWire.readBytes('AQID'), Uint8List.fromList([1, 2, 3]));
      expect(E2eeWire.readBytes([1, 2, 3]), Uint8List.fromList([1, 2, 3]));
      expect(E2eeWire.readBytes({'x': 1}), isNull);
      expect(E2eeWire.readBytes(null), isNull);
      expect(E2eeWire.readBytes(5), isNull);
    });

    test('an epoch may come back as 3 or 3.0', () {
      expect(E2eeWire.readInt(3), 3);
      expect(E2eeWire.readInt(3.0), 3);
      expect(E2eeWire.readInt(null, 9), 9);
    });

    test('a fingerprint tells an edited ciphertext apart', () {
      expect(E2eeWire.fingerprint([1, 2, 3]), E2eeWire.fingerprint([1, 2, 3]));
      expect(E2eeWire.fingerprint([1, 2, 3]),
          isNot(E2eeWire.fingerprint([1, 2, 4])));
    });

    test('the payload round-trips and refuses an unknown version', () {
      expect(const E2eePayload(text: 'x').toJson()['v'], 1,
          reason: 'text stays version 1 so older builds keep reading it');
      final p = E2eePayload(
        text: 'héllo',
        formatting: [
          {'type': 'bold', 'offset': 0, 'length': 2},
        ],
        mentions: [
          {'userId': 'u', 'username': 'bob'},
        ],
        mentionsEveryone: true,
        reply: {'contentPreview': 'q'},
        edit: 3,
      );
      final back = E2eePayload.tryDecode(p.encode())!;
      expect(back.text, 'héllo');
      expect(back.formatting.single['type'], 'bold');
      expect(back.mentions.single['username'], 'bob');
      expect(back.mentionsEveryone, isTrue);
      expect(back.reply!['contentPreview'], 'q');
      expect(back.edit, 3);
      expect(E2eePayload.tryDecode(utf8.encode('{"v":3,"t":"x"}')), isNull);
      expect(E2eePayload.tryDecode(utf8.encode('nope')), isNull);
    });
  });

  group('first run', () {
    test('first device ever: ASK, account, credential, 100 packages + last resort',
        () async {
      final e = FakeE2ee();
      final a = FakeE2eeApi();
      final s = makeService(e, a);
      await s.ensureReady();
      expect(s.status, E2eeStatus.ready);
      expect(a.calls, containsAllInOrder(['myAccount', 'createAccount', 'keyPackageStatus', 'registerDevice']));
      expect(a.askPublic, [8, 8]);
      expect(e.calls, containsAllInOrder(['askGenerate', 'setAsk', 'issueOwnCredential', 'installCredential']));
      final pkgs = a.registrations.single;
      expect(pkgs.where((p) => !p.lastResort).length, 100);
      expect(pkgs.where((p) => p.lastResort).length, 1);
    });

    test('coalesced and done once: a second call makes no more calls', () async {
      final e = FakeE2ee();
      final a = FakeE2eeApi();
      final s = makeService(e, a);
      await Future.wait([s.ensureReady(), s.ensureReady(), s.ensureReady()]);
      final n = a.calls.length;
      await s.ensureReady();
      expect(a.calls.length, n);
      expect(a.registrations.length, 1);
    });

    test('an account that already has an ASK this device lacks: needs link, nothing registered',
        () async {
      final e = FakeE2ee();
      final a = FakeE2eeApi()..askPublic = Uint8List.fromList([8, 8]);
      final s = makeService(e, a);
      await s.ensureReady();
      expect(s.status, E2eeStatus.needsLink);
      expect(a.calls, isNot(contains('registerDevice')));
      expect(a.calls, isNot(contains('createAccount')));
    });

    test('a different server ASK also needs a link', () async {
      final e = FakeE2ee()..ask = Uint8List.fromList([7, 7]);
      final a = FakeE2eeApi()..askPublic = Uint8List.fromList([1, 1]);
      final s = makeService(e, a);
      await s.ensureReady();
      expect(s.status, E2eeStatus.needsLink);
      expect(a.registrations, isEmpty);
    });

    test('no keystore here: quietly no E2EE, no crash, no backend call', () async {
      final e = FakeE2ee()..unavailable = const E2eeUnavailableException();
      final a = FakeE2eeApi();
      final s = makeService(e, a);
      await s.ensureReady();
      expect(s.status, E2eeStatus.noKeys);
      expect(a.calls, isEmpty);
      expect(await s.prepareRoom('r1'), E2eeRoomState.plain);
    });

    test('an unsupported platform is the same quiet state', () async {
      final e = FakeE2ee()..unavailable = const E2eeUnsupportedException();
      final s = makeService(e, FakeE2eeApi());
      await s.ensureReady();
      expect(s.status, E2eeStatus.noKeys);
    });

    test('refills when the stock is low, without a second last resort', () async {
      final e = FakeE2ee()
        ..ask = Uint8List.fromList([7, 7])
        ..credential = Uint8List.fromList([5, 5]);
      final a = FakeE2eeApi()
        ..askPublic = Uint8List.fromList([8, 8])
        ..kpStatus = const E2eeKeyPackageStatus(
          deviceKeyId: 'dk_me',
          remaining: 5,
          hasLastResort: true,
        );
      final s = makeService(e, a);
      await s.ensureReady();
      expect(s.status, E2eeStatus.ready);
      final pkgs = a.registrations.single;
      expect(pkgs.length, 95);
      expect(pkgs.any((p) => p.lastResort), isFalse);
    });

    test('a healthy stock registers nothing', () async {
      final e = FakeE2ee()
        ..ask = Uint8List.fromList([7, 7])
        ..credential = Uint8List.fromList([5, 5]);
      final a = FakeE2eeApi()
        ..askPublic = Uint8List.fromList([8, 8])
        ..kpStatus = const E2eeKeyPackageStatus(
          deviceKeyId: 'dk_me',
          remaining: 80,
          hasLastResort: true,
        );
      final s = makeService(e, a);
      await s.ensureReady();
      expect(a.registrations, isEmpty);
    });
  });

  group('DM upgrade', () {
    test('creates the group, posts commit + welcomes, merges, upgrades', () async {
      final (e, a, s) = await readyDm();
      expect(a.calls, containsAllInOrder(['dmEligibility', 'getAccountKeys', 'claimKeyPackages', 'createGroup', 'upgradeRoom']));
      expect(e.calls, containsAllInOrder(['createGroup', 'addMembers', 'mergePendingCommit']));
      expect(a.upgraded, ['r1']);
      // Both people's devices are leaves; the welcome goes to the other one.
      expect(a.sent.first, {'createGroupLeaves': 2, 'welcomes': 1});
      expect(s.isE2eeRoom('r1'), isTrue);
      expect(e.groups.length, 1);
    });

    test('a server rejection drops the local group and never upgrades', () async {
      final e = FakeE2ee();
      final a = FakeE2eeApi()..createGroupError = Exception('E2EE_BAD_REQUEST');
      final s = makeService(e, a);
      final state = await s.prepareRoom('r1');
      expect(state, E2eeRoomState.plain);
      expect(e.calls, containsAllInOrder(['addMembers', 'discardPendingCommit', 'deleteGroup']));
      expect(e.calls, isNot(contains('mergePendingCommit')));
      expect(e.groups, isEmpty);
      expect(a.upgraded, isEmpty);
      expect(a.calls, isNot(contains('upgradeRoom')));
      expect(s.isE2eeRoom('r1'), isFalse);
    });

    test('a lost race for the group is "waiting", not an error', () async {
      final e = FakeE2ee();
      final a = FakeE2eeApi()..createGroupError = Exception('E2EE_GROUP_EXISTS');
      final s = makeService(e, a);
      expect(await s.prepareRoom('r1'), E2eeRoomState.waiting);
      expect(e.groups, isEmpty);
    });

    test('a peer device without keys keeps the room plaintext (waiting)', () async {
      final a = FakeE2eeApi()
        ..eligibility = const E2eeDmEligibility(
          eligible: false,
          alreadyE2ee: false,
          hasGroup: false,
          reason: 'unkeyed_devices',
          waitingOn: ['peer'],
        );
      final s = makeService(FakeE2ee(), a);
      expect(await s.prepareRoom('r1'), E2eeRoomState.waiting);
      expect(a.calls, isNot(contains('claimKeyPackages')));
    });

    test('a group room or ineligible DM is plain', () async {
      final a = FakeE2eeApi()
        ..eligibility = const E2eeDmEligibility(
          eligible: false,
          alreadyE2ee: false,
          hasGroup: false,
          reason: 'not_dm',
        );
      final s = makeService(FakeE2ee(), a);
      expect(await s.prepareRoom('r1'), E2eeRoomState.plain);
    });

    test('the verdict is asked once per room, not per call', () async {
      final (_, a, s) = await readyDm();
      final n = a.calls.length;
      expect(await s.prepareRoom('r1'), E2eeRoomState.encrypted);
      expect(a.calls.length, n);
    });
  });

  group('send', () {
    test('encrypts first and never puts the text on the wire', () async {
      final (e, a, s) = await readyDm();
      final id = await s.sendText(
        roomId: 'r1',
        payload: const E2eePayload(text: 'secret plans'),
        clientId: 'c1',
      );
      expect(id, startsWith('msg_'));
      final sent = a.sent.firstWhere((m) => m.containsKey('ct'));
      final ct = sent['ct'] as Uint8List;
      expect(utf8.decode(ct, allowMalformed: true), isNot(contains('secret')));
      expect(sent['group'], 'g1');
      expect(e.calls.last, 'encrypt');
    });

    test('stale epoch: refetch the group, re-encrypt, resend once', () async {
      final (e, a, s) = await readyDm();
      a.staleOnce = 1;
      await s.sendText(
        roomId: 'r1',
        payload: const E2eePayload(text: 'hi'),
        clientId: 'c1',
      );
      expect(e.calls.where((c) => c == 'encrypt').length, 2);
      expect(a.calls.where((c) => c == 'sendEncrypted').length, 2);
    });

    test('removals pending: refused, nothing sent', () async {
      final (_, a, s) = await readyDm();
      a.pendingRemovals = 1;
      // The cached ref predates the removal; a fresh one is read.
      s.markE2eeRoom('r1');
      await expectLater(
        () => s.sendText(
          roomId: 'r1',
          payload: const E2eePayload(text: 'x'),
          clientId: 'c2',
        ),
        throwsA(isA<E2eeSendException>()),
      );
    });

    test('a transport failure surfaces (the caller retries, re-encrypting)',
        () async {
      final (_, a, s) = await readyDm();
      a.sendError = Exception('MutationTimeout');
      await expectLater(
        () => s.sendText(
          roomId: 'r1',
          payload: const E2eePayload(text: 'x'),
          clientId: 'c3',
        ),
        throwsException,
      );
      expect(a.sent.where((m) => m.containsKey('ct')), isEmpty);
    });

    test('setting off: throws, makes no call, sends nothing', () async {
      final e = FakeE2ee();
      final a = FakeE2eeApi();
      final s = makeService(e, a, enabled: false);
      await expectLater(
        () => s.sendText(
          roomId: 'r1',
          payload: const E2eePayload(text: 'x'),
          clientId: 'c',
        ),
        throwsA(isA<E2eeSendException>()),
      );
      expect(a.calls, isEmpty);
      expect(e.calls, isEmpty);
    });

    test('the sender keeps its own plaintext under the clientId', () async {
      final cache = MemoryPlainCache();
      final e = FakeE2ee();
      final a = FakeE2eeApi();
      final s = makeService(e, a, cache: cache);
      await s.prepareRoom('r1');
      await s.sendText(
        roomId: 'r1',
        payload: const E2eePayload(text: 'mine'),
        clientId: 'c9',
      );
      final ct = a.sent.firstWhere((m) => m.containsKey('ct'))['ct'] as Uint8List;
      // The echo arrives as a row with the same clientId: found, not decrypted.
      final rows = E2eeRows(service: () => s, couldntDecrypt: () => 'CANT');
      final row = ctRow(ct, id: 'm9', clientId: 'c9')..['userId'] = 'me';
      expect(rows.shape(row)['content'], 'mine');
      expect(e.decryptCalls, 0);
    });
  });

  group('receive', () {
    test('decrypts once per message id, in one batch, then serves the cache',
        () async {
      final (e, _, s) = await readyDm();
      final r1 = ctRow(makeCt('one'), id: 'a', at: 1);
      final r2 = ctRow(makeCt('two'), id: 'b', at: 2);
      await s.openRows([r2, r1]);
      expect(e.decryptCalls, 2);
      expect(e.calls.where((c) => c == 'decryptBatch').length, 1);
      await s.openRows([r1, r2]);
      expect(e.decryptCalls, 2, reason: 'a message key is single use');
      final rows = E2eeRows(service: () => s, couldntDecrypt: () => 'CANT');
      expect(rows.shape(r1)['content'], 'one');
      expect(rows.shape(r2)['content'], 'two');
      expect(rows.shape(r1).containsKey('ct'), isFalse);
    });

    test('overlapping deliveries do not decrypt a message twice', () async {
      final (e, _, s) = await readyDm();
      final r = ctRow(makeCt('x'), id: 'a');
      await Future.wait([s.openRows([r]), s.openRows([r]), s.openRows([r])]);
      expect(e.decryptCalls, 1);
    });

    test('an edit (new ct, same id) is decrypted again', () async {
      final (e, _, s) = await readyDm();
      await s.openRows([ctRow(makeCt('first'), id: 'a')]);
      await s.openRows([ctRow(makeCt('second'), id: 'a')]);
      expect(e.decryptCalls, 2);
      final rows = E2eeRows(service: () => s, couldntDecrypt: () => 'CANT');
      expect(rows.shape(ctRow(makeCt('second'), id: 'a'))['content'], 'second');
    });

    test('a failure shows the neutral line, never the ciphertext', () async {
      final (e, _, s) = await readyDm();
      final bad = ctRow(Uint8List.fromList([1, 2, 3, 4]), id: 'bad');
      final rows = E2eeRows(service: () => s, couldntDecrypt: () => 'CANT');
      // Before the attempt: an ellipsis.
      expect(rows.shape(bad)['content'], E2eeRows.pendingText);
      await s.openRows([bad]);
      final shaped = rows.shape(bad);
      expect(shaped['content'], 'CANT');
      expect(shaped['type'], 'text');
      expect(shaped.containsKey('ct'), isFalse);
      // And it is not retried every delivery.
      final calls = e.decryptCalls;
      await s.openRows([bad]);
      expect(e.decryptCalls, calls);
    });

    test('a media type from a newer build is neutral, not drawn', () async {
      final (_, _, s) = await readyDm();
      final row = ctRow(makeCt('x'), id: 'img')
        ..['type'] = 'image'
        ..['mediaStorageId'] = 'blob';
      await s.openRows([row]);
      final shaped = E2eeRows(service: () => s, couldntDecrypt: () => 'CANT').shape(row);
      expect(shaped['type'], 'text');
      expect(shaped.containsKey('mediaStorageId'), isFalse);
    });

    test('payload formatting, mentions and reply snippet land on the row', () async {
      final (_, _, s) = await readyDm();
      final p = E2eePayload(
        text: 'hi @bob',
        formatting: [
          {'type': 'bold', 'offset': 0, 'length': 2},
        ],
        mentions: [
          {'userId': 'u2', 'username': 'bob'},
        ],
        reply: {'contentPreview': 'quoted', 'senderName': 'Ann'},
      );
      final ct = Uint8List.fromList([0xAA, 2, ...p.encode().map((x) => x ^ 0x5a)]);
      final row = ctRow(ct, id: 'a')
        ..['replyToPreview'] = {'senderId': 'peer', 'contentPreview': '', 'type': 'text'};
      await s.openRows([row]);
      final shaped = E2eeRows(service: () => s, couldntDecrypt: () => 'CANT').shape(row);
      expect(shaped['content'], 'hi @bob');
      expect((shaped['formatting'] as List).single['type'], 'bold');
      expect((shaped['mentions'] as List).single['username'], 'bob');
      expect(shaped['replyToPreview']['contentPreview'], 'quoted');
      expect(shaped['replyToPreview']['senderId'], 'peer');
    });

    test('a plaintext row passes through as the same object', () {
      final rows = E2eeRows(service: () => null, couldntDecrypt: () => 'CANT');
      final raw = {'_id': 'p', 'roomId': 'r1', 'content': 'hello', 'createdAt': 1};
      expect(identical(rows.shape(raw), raw), isTrue);
      expect(E2eeRows.anyE2ee([raw]), isFalse);
    });

    test('the server\'s "update to read" placeholder (no ct) is untouched', () {
      final rows = E2eeRows(service: () => null, couldntDecrypt: () => 'CANT');
      final raw = {'_id': 'p', 'e2ee': 1, 'content': 'Update MonkeyHub', 'createdAt': 1};
      expect(identical(rows.shape(raw), raw), isTrue);
    });

    test('with the setting off a ciphertext row is the neutral line', () {
      final rows = E2eeRows(service: () => null, couldntDecrypt: () => 'CANT');
      final shaped = rows.shape(ctRow(makeCt('x')));
      expect(shaped['content'], 'CANT');
      expect(shaped.containsKey('ct'), isFalse);
    });

    test('shapeAll (paged paths) decrypts missing rows first', () async {
      final (e, _, s) = await readyDm();
      final rows = E2eeRows(service: () => s, couldntDecrypt: () => 'CANT');
      final out = await rows.shapeAll([
        ctRow(makeCt('p1'), id: 'a', at: 1),
        ctRow(makeCt('p2'), id: 'b', at: 2),
      ]);
      expect([for (final r in out) r['content']], ['p1', 'p2']);
      expect(e.calls.where((c) => c == 'decryptBatch').length, 1);
    });
  });

  group('setting off', () {
    test('no engine call and no backend call from any entry point', () async {
      final e = FakeE2ee();
      final a = FakeE2eeApi();
      final s = makeService(e, a, enabled: false);
      await s.ensureReady();
      await s.refillIfLow();
      expect(await s.prepareRoom('r1'), E2eeRoomState.plain);
      await s.openRows([ctRow(makeCt('x'))]);
      expect(a.calls, isEmpty);
      expect(e.calls, isEmpty);
      expect(s.status, E2eeStatus.idle);
    });
  });
}
