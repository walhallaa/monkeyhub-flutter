import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/auth/device_login_link.dart';
import 'package:monkeyhub/auth/recovery_phrase.dart';
import 'package:monkeyhub/backend/convex_client.dart' show ServerRefusal;
import 'package:monkeyhub/e2ee/e2ee.dart';
import 'package:monkeyhub/e2ee/e2ee_identity.dart';
import 'package:monkeyhub/e2ee/e2ee_plain_cache.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart';
import 'package:monkeyhub/e2ee/e2ee_wire.dart';

import 'e2ee_fakes.dart';

/// docs/design/e2ee.html 8.1, 8.2, 14: phrase backup and restore, device link
/// over the QR row, and reset, against a fake engine, fake archive crypto and
/// one shared fake server.

class _Server {
  Uint8List? askPublic;
  Uint8List? wrappedAsk;
  Uint8List? wrappedAk;
  String phraseHash = '';
  int resets = 0;

  /// The link row: status plus the sealed blob, pushed to the subscriber.
  void Function(String status, Uint8List? sealed)? linkListener;
  String? linkRequestId;
  Uint8List? lastSealed;
  bool finished = false;

  void approve(Uint8List sealed) {
    lastSealed = sealed;
    linkListener?.call('approved', sealed);
  }
}

/// ASK secret [s] has public key reversed(s); a "wrap" is key 0 secret.
class _Crypto implements E2eeArchiveCrypto {
  @override
  Future<Uint8List> deriveWrapKey(String p) async =>
      Uint8List.fromList(utf8.encode('wk:$p'));

  @override
  Future<Uint8List> wrapAsk(Uint8List k, Uint8List s) async =>
      Uint8List.fromList([...k, 0, ...s]);

  @override
  Future<Uint8List> unwrapAsk(Uint8List k, Uint8List w) async => _unwrap(k, w);

  @override
  Future<Uint8List> wrapAk(Uint8List k, Uint8List ak) async =>
      Uint8List.fromList([...k, 0, ...ak]);

  @override
  Future<Uint8List> unwrapAk(Uint8List k, Uint8List w) async => _unwrap(k, w);

  Uint8List _unwrap(Uint8List k, Uint8List w) {
    final i = w.indexOf(0);
    if (i < 0 || !_eq(w.sublist(0, i), k)) throw StateError('aead');
    return Uint8List.fromList(w.sublist(i + 1));
  }

  @override
  Future<Uint8List> askPublicOf(Uint8List s) async =>
      Uint8List.fromList(s.reversed.toList());
}

bool _eq(List<int> a, List<int> b) =>
    a.length == b.length && Iterable.generate(a.length).every((i) => a[i] == b[i]);

class _Engine extends FakeE2ee {
  _Engine(this.hpke);
  final int hpke;
  late int nextSecret = 40 + hpke * 20;
  final sealCalls = <Uint8List>[];

  @override
  Future<E2eeDeviceKeys> ensureDeviceKeys() async {
    calls.add('ensureDeviceKeys');
    return E2eeDeviceKeys(
      sigPub: Uint8List.fromList([1, hpke]),
      hpkePub: Uint8List.fromList([hpke]),
    );
  }

  @override
  Future<Uint8List> setAsk(Uint8List askSecret) async {
    calls.add('setAsk');
    ask = askSecret;
    return Uint8List.fromList(askSecret.reversed.toList());
  }

  @override
  Future<E2eeKeyPair> askGenerate() async {
    calls.add('askGenerate');
    final s = Uint8List.fromList([nextSecret, nextSecret + 1]);
    nextSecret += 10;
    return E2eeKeyPair(
      secret: s,
      public: Uint8List.fromList(s.reversed.toList()),
    );
  }

  /// "Seal": the target key, the aad and the plaintext, masked. A real seal
  /// would be HPKE; here only the right target and aad can open it.
  @override
  Future<Uint8List> sealSignal({
    required Uint8List targetHpkePub,
    required Uint8List plaintext,
    required Uint8List aad,
  }) async {
    final out = Uint8List.fromList([
      0xEE,
      ...targetHpkePub,
      aad.length,
      ...aad,
      ...plaintext.map((x) => x ^ 0x5a),
    ]);
    sealCalls.add(out);
    return out;
  }

  @override
  Future<E2eeOpenedSignal> openSignal({
    required Uint8List sealed,
    required Uint8List aad,
    required List<E2eePinnedAsk> pins,
  }) async {
    calls.add('openSignal');
    if (sealed.isEmpty || sealed[0] != 0xEE || sealed[1] != hpke) {
      throw StateError('not for me');
    }
    final aadLen = sealed[2];
    if (!_eq(sealed.sublist(3, 3 + aadLen), aad)) throw StateError('aad');
    return E2eeOpenedSignal(
      senderUserId: 'me',
      senderDeviceSigPub: Uint8List(1),
      senderDeviceHpkePub: Uint8List(1),
      payload: Uint8List.fromList([
        for (final x in sealed.sublist(3 + aadLen)) x ^ 0x5a,
      ]),
    );
  }
}

class _Api extends FakeE2eeApi {
  _Api(this.server);
  final _Server server;

  @override
  Future<Uint8List?> e2eeAccountAskPublic() async {
    calls.add('myAccount');
    return server.askPublic;
  }

  @override
  Future<void> e2eeCreateAccount(Uint8List askPublic) async {
    calls.add('createAccount');
    server.askPublic = askPublic;
    askPublicSet = askPublic;
  }

  Uint8List? askPublicSet;

  @override
  Future<E2eeAccountRecovery?> e2eeAccountRecovery() async {
    final p = server.askPublic;
    if (p == null) return null;
    return E2eeAccountRecovery(
      askPublic: p,
      askVersion: 1,
      wrappedAsk: server.wrappedAsk,
      wrappedAk: server.wrappedAk,
    );
  }

  @override
  Future<void> e2eeSetPhraseBackup({
    required String recoveryKeyHash,
    required Uint8List wrappedAsk,
    Uint8List? wrappedAk,
  }) async {
    calls.add('setPhraseBackup');
    if (recoveryKeyHash != server.phraseHash) {
      throw ServerRefusal('E2EE_BAD_PHRASE');
    }
    server.wrappedAsk = wrappedAsk;
    server.wrappedAk = wrappedAk;
  }

  @override
  Future<void> e2eeResetAccount(Uint8List askPublic) async {
    calls.add('resetAccount');
    server.resets++;
    server.askPublic = askPublic;
    server.wrappedAsk = null;
    server.wrappedAk = null;
  }

  @override
  Future<({String requestId, DateTime expiresAt})> e2eeCreateLinkRequest({
    required String deviceInfo,
    required Uint8List hpkePublic,
    required Uint8List nonce,
  }) async {
    calls.add('createLinkRequest');
    server.linkRequestId = 'a' * 32;
    return (
      requestId: server.linkRequestId!,
      expiresAt: DateTime.now().add(const Duration(minutes: 3)),
    );
  }

  @override
  Future<void Function()> e2eeSubscribeLinkTransfer({
    required String requestId,
    required void Function(String status, Uint8List? sealedTransfer) onData,
    void Function(Object error)? onError,
  }) async {
    server.linkListener = onData;
    return () => server.linkListener = null;
  }

  @override
  Future<void> e2eeFinishLink(String requestId) async {
    calls.add('finishLink');
    server.finished = true;
  }
}

class _Rig {
  _Rig({String phrase = ''})
      : server = _Server() {
    final p = phrase.isEmpty ? RecoveryPhrase.generate(random: Random(3)) : null;
    canonical = phrase.isEmpty ? p!.canonical : phrase;
    server.phraseHash = recoveryPhraseHash(canonical);
  }
  final _Server server;
  late final String canonical;

  /// A device with its own engine, api view and service.
  ({_Engine e, _Api a, E2eeService s}) device(int hpke) {
    final e = _Engine(hpke);
    final a = _Api(server);
    final s = E2eeService(
      e2ee: e,
      api: a,
      plain: MemoryPlainCache(),
      userId: () => 'me',
      deviceId: () async => 'dev$hpke',
      peerOf: (_) => 'peer',
      enabled: () => true,
      supported: () => true,
      platform: 'test',
      random: Random(hpke),
    )..archiveCryptoOverride = _Crypto();
    return (e: e, a: a, s: s);
  }
}

void main() {
  group('first run provisions the archive key', () {
    test('the ASK and the AK are created together on device one', () async {
      final r = _Rig();
      final d = r.device(1);
      await d.s.ensureReady();
      expect(d.s.status, E2eeStatus.ready);
      final ak = await d.e.metaGet(E2eeIdentity.archiveKeyMeta);
      expect(ak, isNotNull);
      expect(ak!.length, 32);
    });
  });

  group('recovery phrase backup', () {
    test('wraps the ASK and AK and stores them; the phrase hash proves ownership', () async {
      final r = _Rig();
      final d = r.device(1);
      await d.s.ensureReady();
      await d.s.identity.backUpWithPhrase(r.canonical);
      expect(r.server.wrappedAsk, isNotNull);
      expect(r.server.wrappedAk, isNotNull);
      // Never the secret in the clear: the blob is the (fake) AEAD output.
      expect(r.server.wrappedAsk, isNot(equals(d.e.ask)));
      expect(await d.s.identity.hasPhraseBackup(), isTrue);
    });

    test('odd case and spacing are the same phrase', () async {
      final r = _Rig();
      final d = r.device(1);
      await d.s.ensureReady();
      final messy = '  ${r.canonical.toUpperCase().replaceAll(' ', '\n')}  ';
      await d.s.identity.backUpWithPhrase(messy);
      expect(r.server.wrappedAsk, isNotNull);
    });

    test('a legacy freehand phrase cannot derive a key: refused before any call', () async {
      final r = _Rig();
      final d = r.device(1);
      await d.s.ensureReady();
      final n = d.a.calls.length;
      await expectLater(
        d.s.identity.backUpWithPhrase('my dog barney'),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.badPhraseFormat)),
      );
      expect(d.a.calls.length, n);
    });

    test('a well-formed phrase that is not this account\'s: wrong phrase, nothing stored', () async {
      final r = _Rig();
      final d = r.device(1);
      await d.s.ensureReady();
      final other = RecoveryPhrase.generate(random: Random(99)).canonical;
      await expectLater(
        d.s.identity.backUpWithPhrase(other),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.wrongPhrase)),
      );
      expect(r.server.wrappedAsk, isNull);
    });

    test('a device without the ASK cannot back up', () async {
      final r = _Rig();
      final a = r.device(1);
      await a.s.ensureReady();
      final b = r.device(2);
      await b.s.ensureReady();
      expect(b.s.status, E2eeStatus.needsLink);
      await expectLater(
        b.s.identity.backUpWithPhrase(r.canonical),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.notHolder)),
      );
    });

    test('rotation: a holder re-wraps under the new phrase; a non-holder stays silent', () async {
      final r = _Rig();
      final a = r.device(1);
      await a.s.ensureReady();
      await a.s.identity.backUpWithPhrase(r.canonical);
      final old = r.server.wrappedAsk;
      // The server dropped the old blobs and holds the new phrase's hash.
      final fresh = RecoveryPhrase.generate(random: Random(7));
      r.server
        ..wrappedAsk = null
        ..wrappedAk = null
        ..phraseHash = recoveryPhraseHash(fresh.canonical);
      await a.s.identity.rewrapAfterRotation(fresh);
      expect(r.server.wrappedAsk, isNotNull);
      expect(r.server.wrappedAsk, isNot(equals(old)));
      // The old phrase no longer restores.
      final b = r.device(2);
      await b.s.ensureReady();
      await expectLater(
        b.s.identity.restoreWithPhrase(r.canonical),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.wrongPhrase)),
      );
      // A device that cannot back up does not throw out of the rotation hook.
      await b.s.identity.rewrapAfterRotation(fresh);
    });
  });

  group('restore with the recovery phrase', () {
    test('needsLink -> restore -> ready: ASK installed, credential issued, device registered', () async {
      final r = _Rig();
      final a = r.device(1);
      await a.s.ensureReady();
      await a.s.identity.backUpWithPhrase(r.canonical);

      final b = r.device(2);
      await b.s.ensureReady();
      expect(b.s.status, E2eeStatus.needsLink);
      expect(b.a.registrations, isEmpty);

      await b.s.identity.restoreWithPhrase(r.canonical);
      expect(b.s.status, E2eeStatus.ready);
      expect(b.e.ask, a.e.ask);
      expect(b.e.calls, containsAllInOrder(['setAsk', 'issueOwnCredential', 'installCredential']));
      expect(b.a.registrations, hasLength(1));
      // The AK came along.
      expect(await b.e.metaGet(E2eeIdentity.archiveKeyMeta),
          await a.e.metaGet(E2eeIdentity.archiveKeyMeta));
    });

    test('a wrong phrase is a clear error and persists nothing', () async {
      final r = _Rig();
      final a = r.device(1);
      await a.s.ensureReady();
      await a.s.identity.backUpWithPhrase(r.canonical);
      final b = r.device(2);
      await b.s.ensureReady();
      final wrong = RecoveryPhrase.generate(random: Random(99)).canonical;
      await expectLater(
        b.s.identity.restoreWithPhrase(wrong),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.wrongPhrase)),
      );
      expect(b.e.ask, isNull);
      expect(b.e.calls, isNot(contains('setAsk')));
      expect(b.e.calls, isNot(contains('installCredential')));
      expect(b.s.status, E2eeStatus.needsLink);
      expect(await b.e.metaGet(E2eeIdentity.archiveKeyMeta), isNull);
    });

    test('a key that opens but is not the account\'s ASK is refused before it is stored', () async {
      final r = _Rig();
      final a = r.device(1);
      await a.s.ensureReady();
      await a.s.identity.backUpWithPhrase(r.canonical);
      // The account's key moved on (a reset elsewhere) but a stale blob remained.
      r.server.askPublic = Uint8List.fromList([5, 5, 5]);
      final b = r.device(2);
      await b.s.ensureReady();
      await expectLater(
        b.s.identity.restoreWithPhrase(r.canonical),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.askMismatch)),
      );
      expect(b.e.ask, isNull);
      expect(b.e.calls, isNot(contains('setAsk')));
    });

    test('no backup yet: says so', () async {
      final r = _Rig();
      await r.device(1).s.ensureReady();
      final b = r.device(2);
      await b.s.ensureReady();
      await expectLater(
        b.s.identity.restoreWithPhrase(r.canonical),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.noBackup)),
      );
    });

    test('a malformed phrase is refused before any server call', () async {
      final r = _Rig();
      await r.device(1).s.ensureReady();
      final b = r.device(2);
      await b.s.ensureReady();
      final n = b.a.calls.length;
      await expectLater(
        b.s.identity.restoreWithPhrase('one two three'),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.badPhraseFormat)),
      );
      expect(b.a.calls.length, n);
    });
  });

  group('device link', () {
    Future<({_Rig r, dynamic a, dynamic b})> pair() async {
      final r = _Rig();
      final a = r.device(1);
      await a.s.ensureReady();
      final b = r.device(2);
      await b.s.ensureReady();
      expect(b.s.status, E2eeStatus.needsLink);
      return (r: r, a: a, b: b);
    }

    test('the approver seals {ASK, AK} to the QR key; the new device opens it and continues first run', () async {
      final w = await pair();
      final a = w.a, b = w.b;
      final session = await b.s.identity.startLink();
      // The QR carries the key and nonce, so the server cannot swap them.
      final qr = parseDeviceLinkQr(session.uri)!;
      expect(qr.isLink, isTrue);
      expect(qr.requestId, session.requestId);
      expect(qr.hpkePublic, [2]);

      final sealed = await a.s.identity.sealTransferFor(qr);
      // The server only ever relays this blob; the ASK secret is not in it as-is.
      expect(_contains(sealed, a.e.ask!), isFalse);
      w.r.server.approve(sealed);
      await session.done;

      expect(b.s.status, E2eeStatus.ready);
      expect(b.e.ask, a.e.ask);
      expect(await b.e.metaGet(E2eeIdentity.archiveKeyMeta),
          await a.e.metaGet(E2eeIdentity.archiveKeyMeta));
      expect(b.a.registrations, hasLength(1));
      expect(w.r.server.finished, isTrue);
    });

    test('a blob sealed for another request (another aad) is refused, nothing stored', () async {
      final w = await pair();
      final a = w.a, b = w.b;
      final session = await b.s.identity.startLink();
      final qr = parseDeviceLinkQr(session.uri)!;
      final wrongQr = DeviceLinkQr(
        requestId: 'b' * 32,
        hpkePublic: qr.hpkePublic,
        nonce: qr.nonce,
      );
      w.r.server.approve(await a.s.identity.sealTransferFor(wrongQr));
      await expectLater(
        session.done,
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.linkInvalid)),
      );
      expect(b.e.ask, isNull);
    });

    test('sealed to a different device key: refused', () async {
      final w = await pair();
      final a = w.a, b = w.b;
      final session = await b.s.identity.startLink();
      final qr = parseDeviceLinkQr(session.uri)!;
      final other = DeviceLinkQr(
        requestId: qr.requestId,
        hpkePublic: [77],
        nonce: qr.nonce,
      );
      w.r.server.approve(await a.s.identity.sealTransferFor(other));
      await expectLater(session.done, throwsA(isA<E2eeIdentityException>()));
      expect(b.e.ask, isNull);
    });

    test('a transferred key that is not the account\'s ASK is refused', () async {
      final w = await pair();
      final a = w.a, b = w.b;
      final session = await b.s.identity.startLink();
      final qr = parseDeviceLinkQr(session.uri)!;
      final sealed = await a.s.identity.sealTransferFor(qr);
      // The account moved on while the request was open.
      w.r.server.askPublic = Uint8List.fromList([9, 9, 9]);
      w.r.server.approve(sealed);
      await expectLater(
        session.done,
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.askMismatch)),
      );
      expect(b.e.ask, isNull);
    });

    test('denied and expired end the wait with a clear code', () async {
      final w = await pair();
      final b = w.b;
      final s1 = await b.s.identity.startLink();
      w.r.server.linkListener!('denied', null);
      await expectLater(
        s1.done,
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.linkDenied)),
      );
      final s2 = await b.s.identity.startLink();
      w.r.server.linkListener!('expired', null);
      await expectLater(
        s2.done,
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.linkExpired)),
      );
    });

    test('cancelling stops listening', () async {
      final w = await pair();
      final session = await w.b.s.identity.startLink();
      // ignore: unawaited_futures
      session.done.catchError((_) {});
      session.cancel();
      expect(w.r.server.linkListener, isNull);
    });

    test('a device without the key cannot approve a link', () async {
      final w = await pair();
      final b = w.b;
      final c = w.r.device(3);
      await c.s.ensureReady();
      final session = await c.s.identity.startLink();
      // ignore: unawaited_futures
      session.done.catchError((_) {});
      await expectLater(
        b.s.identity.sealTransferFor(parseDeviceLinkQr(session.uri)!),
        throwsA(isA<E2eeIdentityException>()
            .having((e) => e.code, 'code', E2eeIdentityException.notHolder)),
      );
      session.cancel();
    });

    test('a half link (key without nonce) is no link', () {
      final id = 'c' * 32;
      expect(parseDeviceLinkQr('monkeyhub://devicelogin?r=$id&k=0102')!.isLink, isFalse);
      expect(parseDeviceLinkQr('monkeyhub://devicelogin?r=$id&k=zz&n=0102')!.isLink, isFalse);
      expect(parseDeviceLinkQr('monkeyhub://devicelogin?r=$id')!.isLink, isFalse);
      final uri = deviceLinkUri(requestId: id, hpkePublic: [1, 255], nonce: [3, 4]);
      final back = parseDeviceLinkQr(uri)!;
      expect(back.hpkePublic, [1, 255]);
      expect(back.nonce, [3, 4]);
      expect(parseDeviceLoginRequestId(uri), id);
      expect(isDeviceLoginUri(uri), isTrue);
    });
  });

  group('reset', () {
    test('a new ASK, the server told, this device registers again', () async {
      final r = _Rig();
      final a = r.device(1);
      await a.s.ensureReady();
      await a.s.identity.backUpWithPhrase(r.canonical);
      final oldAsk = a.e.ask;

      final b = r.device(2);
      await b.s.ensureReady();
      expect(b.s.status, E2eeStatus.needsLink);
      await b.s.identity.resetEncryption();

      expect(r.server.resets, 1);
      expect(r.server.wrappedAsk, isNull); // the old phrase blobs are gone
      expect(b.e.ask, isNot(oldAsk));
      expect(r.server.askPublic, Uint8List.fromList(b.e.ask!.reversed.toList()));
      expect(b.s.status, E2eeStatus.ready);
      expect(b.a.registrations, hasLength(1));
      expect(await b.e.metaGet(E2eeIdentity.archiveKeyMeta), isNotNull);
    });

    test('a failed server call leaves the device untouched', () async {
      final r = _Rig();
      await r.device(1).s.ensureReady();
      final b = r.device(2);
      await b.s.ensureReady();
      final api = _FailingResetApi(r.server);
      final s = E2eeService(
        e2ee: b.e,
        api: api,
        plain: MemoryPlainCache(),
        userId: () => 'me',
        deviceId: () async => 'dev2',
        peerOf: (_) => null,
        enabled: () => true,
        supported: () => true,
        platform: 'test',
      )..archiveCryptoOverride = _Crypto();
      await expectLater(s.identity.resetEncryption(), throwsA(isA<StateError>()));
      expect(b.e.ask, isNull);
      expect(b.e.calls, isNot(contains('setAsk')));
    });
  });
}

class _FailingResetApi extends _Api {
  _FailingResetApi(super.server);
  @override
  Future<void> e2eeResetAccount(Uint8List askPublic) async =>
      throw StateError('offline');
}

bool _contains(Uint8List hay, Uint8List needle) {
  for (var i = 0; i + needle.length <= hay.length; i++) {
    if (_eq(hay.sublist(i, i + needle.length), needle)) return true;
  }
  return false;
}
