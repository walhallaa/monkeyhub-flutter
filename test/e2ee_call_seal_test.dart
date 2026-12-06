import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/call_api.dart';
import 'package:monkeyhub/backend/convex_client.dart';
import 'package:monkeyhub/e2ee/e2ee.dart';
import 'package:monkeyhub/e2ee/e2ee_call_seal.dart';
import 'package:monkeyhub/e2ee/e2ee_safety.dart';

import 'e2ee_fakes.dart';

/// A "cipher" that records its AAD and never contains the plaintext in clear.
class _SealFake extends FakeE2ee {
  String senderUser = 'alice';
  Uint8List senderSig = Uint8List.fromList([1, 1]);
  bool failOpen = false;
  Uint8List xor(List<int> b) => Uint8List.fromList([for (final x in b) x ^ 0x5a]);

  @override
  Future<Uint8List> sealSignal({
    required Uint8List targetHpkePub,
    required Uint8List plaintext,
    required Uint8List aad,
  }) async =>
      Uint8List.fromList(utf8.encode(jsonEncode({
        't': targetHpkePub.toList(),
        'a': base64.encode(aad),
        'p': base64.encode(xor(plaintext)),
      })));

  @override
  Future<E2eeOpenedSignal> openSignal({
    required Uint8List sealed,
    required Uint8List aad,
    required List<E2eePinnedAsk> pins,
  }) async {
    if (failOpen) throw StateError('bad signature');
    final j = jsonDecode(utf8.decode(sealed)) as Map;
    if (j['a'] != base64.encode(aad)) throw StateError('aad mismatch');
    return E2eeOpenedSignal(
      senderUserId: senderUser,
      senderDeviceSigPub: senderSig,
      senderDeviceHpkePub: Uint8List(0),
      payload: xor(base64.decode(j['p'] as String)),
    );
  }
}

class _Cv extends Fake implements ConvexBackend {
  final mutations = <(String, Map<String, dynamic>)>[];
  final queries = <String>[];
  Object? plan;
  @override
  Future<dynamic> mutation(String name, Map<String, dynamic> rawArgs) async {
    mutations.add((name, rawArgs));
    return null;
  }

  @override
  Future<dynamic> query(String name, Map<String, dynamic> rawArgs) async {
    queries.add(name);
    if (plan == null) throw StateError('no such function');
    return plan;
  }
}

Map<String, dynamic> plan({
  bool allKeyed = true,
  List<String> devices = const ['bob1'],
  String? holder,
  String peer = 'bob',
}) =>
    {
      'peerUserId': peer,
      'askPublic': [8, 9],
      'allKeyed': allKeyed,
      'holderDeviceId': holder,
      'devices': [
        for (final d in devices)
          {
            'deviceId': d,
            'sigPublic': [2, 2],
            'hpkePublic': [d.codeUnitAt(d.length - 1)],
            'credential': [0],
          },
      ],
    };

const _sdp = 'v=0\r\na=fingerprint:sha-256 AB:CD:EF\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n';
final _offer = jsonEncode({'sdp': _sdp, 'type': 'offer'});

Future<void> send(CallApi api, {String kind = 'offer', String? payload, String? target}) =>
    api.sendCallSignal(
      callId: 'c1',
      fromUserId: 'alice',
      toUserId: 'bob',
      kind: kind,
      payload: payload ?? _offer,
      fromDeviceId: 'alice1',
      targetDeviceId: target,
    );

void main() {
  late _Cv cv;
  late CallApi api;
  late _SealFake e;
  var on = true;

  E2eeCallSealer sealer(_SealFake fake, CallApi a, {String me = 'alice'}) =>
      E2eeCallSealer(
        e2ee: fake,
        api: a,
        userId: () => me,
        enabled: () => on,
        safety: () => E2eeSafety(e2ee: fake),
      );

  setUp(() {
    on = true;
    cv = _Cv()..plan = plan();
    api = CallApi(cv);
    e = _SealFake();
    api.sealer = sealer(e, api);
  });

  test('both keyed: offer goes out sealed, one row per device, no SDP in the clear', () async {
    cv.plan = plan(devices: ['bob1', 'bob2']);
    await send(api);
    expect(cv.mutations.length, 2);
    for (final m in cv.mutations) {
      expect(m.$1, 'calls:sendSignal');
      expect(m.$2['payload'], '{}');
      expect(m.$2['sealed'], isA<String>());
      expect(jsonEncode(m.$2).contains('AB:CD'), isFalse);
    }
    expect(cv.mutations.map((m) => m.$2['targetDeviceId']).toSet(), {'bob1', 'bob2'});
  });

  test('an old-build sibling (not allKeyed) keeps the plaintext path, args identical to today', () async {
    cv.plan = plan(allKeyed: false);
    await send(api);
    expect(cv.mutations.single.$2, {
      'callId': 'c1',
      'fromUserId': 'alice',
      'toUserId': 'bob',
      'kind': 'offer',
      'payload': _offer,
      'fromDeviceId': 'alice1',
    });
  });

  test('a targeted signal seals when the target is keyed even with unkeyed siblings', () async {
    cv.plan = plan(allKeyed: false);
    await send(api, kind: 'ice', payload: '{"c":1}', target: 'bob1');
    expect(cv.mutations.single.$2['sealed'], isNotNull);
    expect(cv.mutations.single.$2['targetDeviceId'], 'bob1');
  });

  test('setting off, no plan, unsealable kind: plaintext, unchanged', () async {
    on = false;
    await send(api);
    expect(cv.queries, isEmpty);
    expect(cv.mutations.single.$2['payload'], _offer);
    expect(cv.mutations.single.$2.containsKey('sealed'), isFalse);

    on = true;
    cv.mutations.clear();
    cv.plan = null; // older server
    await send(api);
    expect(cv.mutations.single.$2['payload'], _offer);

    cv.plan = plan();
    await send(api, kind: 'bye', payload: '{}');
    expect(cv.mutations.last.$2.containsKey('sealed'), isFalse);
  });

  test('no sealer at all: sendCallSignal is exactly the old call', () async {
    api.sealer = null;
    await send(api, target: 'bob1');
    expect(cv.queries, isEmpty);
    expect(cv.mutations.single.$2['targetDeviceId'], 'bob1');
    expect(cv.mutations.single.$2['payload'], _offer);
  });

  group('receiving', () {
    late _Cv cvB;
    late CallApi apiB;
    late _SealFake eB;
    late E2eeCallSealer rx;

    Future<Map<String, dynamic>> sealedRow({String payload = ''}) async {
      cv.plan = plan(devices: ['bob1']);
      await send(api, payload: payload.isEmpty ? _offer : payload);
      final m = cv.mutations.last.$2;
      return {
        '_id': 's1',
        'callId': 'c1',
        'kind': 'offer',
        'fromUserId': 'alice',
        'fromDeviceId': 'alice1',
        'targetDeviceId': 'bob1',
        'payload': m['payload'],
        'sealed': m['sealed'],
      };
    }

    setUp(() {
      cvB = _Cv()
        ..plan = {
          'peerUserId': 'alice',
          'askPublic': [8, 8],
          'allKeyed': true,
          'holderDeviceId': null,
          'devices': [
            {'deviceId': 'alice1', 'sigPublic': [1, 1], 'hpkePublic': [1], 'credential': [0]},
          ],
        };
      apiB = CallApi(cvB);
      eB = _SealFake();
      rx = sealer(eB, apiB, me: 'bob');
      apiB.sealer = rx;
    });

    test('opens a sealed offer and hands the real payload on', () async {
      final row = await sealedRow();
      final out = await rx.open(row);
      expect(out!['payload'], _offer);
      expect(rx.isSealed('c1'), isTrue);
    });

    test('opening works with the setting off', () async {
      final row = await sealedRow();
      on = false;
      expect((await rx.open(row))!['payload'], _offer);
    });

    test('a failing open (bad signature or pin) rejects', () async {
      final row = await sealedRow();
      eB.failOpen = true;
      expect(() => rx.open(row), throwsStateError);
    });

    test('a different sender user or device key rejects', () async {
      final row = await sealedRow();
      eB.senderUser = 'mallory';
      expect(await rx.open(row), isNull);
      eB.senderUser = 'alice';
      eB.senderSig = Uint8List.fromList([6, 6]);
      expect(await rx.open(row), isNull);
    });

    test('a row replayed under another header (aad) rejects', () async {
      final row = await sealedRow();
      row['kind'] = 'answer';
      expect(() => rx.open(row), throwsStateError);
    });

    test('DTLS fingerprint that does not match the sealed one rejects', () async {
      // Sender seals a payload whose fp list is for _sdp, then the sealed
      // payload text itself carries a rewritten SDP: build it by hand.
      final forged = jsonEncode({'sdp': _sdp.replaceAll('AB:CD:EF', '11:22:33'), 'type': 'offer'});
      final body = utf8.encode(jsonEncode({
        'v': 1,
        'k': 'offer',
        'c': 'c1',
        'p': forged,
        'fp': ['sha-256 AB:CD:EF'],
      }));
      final aad = E2eeCallSealer.aad(
        callId: 'c1', kind: 'offer', from: 'alice', to: 'bob',
        toDevice: 'bob1', fromDevice: 'alice1',
      );
      final sealed = await eB.sealSignal(
        targetHpkePub: Uint8List(1), plaintext: Uint8List.fromList(body), aad: aad,
      );
      final out = await rx.open({
        'callId': 'c1', 'kind': 'offer', 'fromUserId': 'alice',
        'fromDeviceId': 'alice1', 'targetDeviceId': 'bob1',
        'payload': '{}', 'sealed': base64Url.encode(sealed),
      });
      expect(out, isNull);
    });

    test('plaintext rows pass; after a sealed one, plaintext SDP/ICE is a dropped downgrade', () async {
      final plain = {'callId': 'c1', 'kind': 'ice', 'fromUserId': 'alice', 'payload': '{}'};
      expect(await rx.open(plain), same(plain));
      await rx.open(await sealedRow());
      expect(await rx.open(plain), isNull);
      // Lifecycle kinds stay readable.
      final bye = {'callId': 'c1', 'kind': 'bye', 'fromUserId': 'alice', 'payload': '{}'};
      expect(await rx.open(bye), same(bye));
    });
  });

  test('sdpFingerprints normalises and de-duplicates', () {
    expect(
      E2eeCallSealer.sdpFingerprints('a=fingerprint:SHA-256 ab:cd\r\na=fingerprint:sha-256 AB:CD\r\n'),
      ['sha-256 AB:CD'],
    );
  });
}
