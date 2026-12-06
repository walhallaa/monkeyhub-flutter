import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:convex_flutter/convex_flutter.dart'
    show
        E2eePinnedAsk,
        e2EeArchiveDeriveWrapKey,
        e2EeArchiveUnwrapAsk,
        e2EeArchiveUnwrapKey,
        e2EeArchiveWrapAsk,
        e2EeArchiveWrapKey,
        e2EeAskImport,
        ensureRustLibInitialized;
import 'package:flutter/foundation.dart';

import '../auth/device_login_link.dart';
import '../auth/recovery_phrase.dart';
import '../backend/chat_api.dart';
import '../data/settings_store.dart';
import 'e2ee.dart';

/// The Rust archive calls (third_party/mh_crypto archive.rs) the identity code
/// needs, behind an interface so tests run without the native library.
abstract class E2eeArchiveCrypto {
  /// HKDF(normalized phrase, "mh-archive-v1").
  Future<Uint8List> deriveWrapKey(String canonicalPhrase);
  Future<Uint8List> wrapAsk(Uint8List wrapKey, Uint8List askSecret);

  /// Throws when [wrapKey] is wrong (AEAD failure).
  Future<Uint8List> unwrapAsk(Uint8List wrapKey, Uint8List wrapped);
  Future<Uint8List> wrapAk(Uint8List wrapKey, Uint8List archiveKey);
  Future<Uint8List> unwrapAk(Uint8List wrapKey, Uint8List wrapped);

  /// The public half of an ASK secret, without storing anything.
  Future<Uint8List> askPublicOf(Uint8List askSecret);
}

class RustArchiveCrypto implements E2eeArchiveCrypto {
  const RustArchiveCrypto();

  Future<void> _init() => ensureRustLibInitialized();

  @override
  Future<Uint8List> deriveWrapKey(String canonicalPhrase) async {
    await _init();
    return e2EeArchiveDeriveWrapKey(phrase: canonicalPhrase);
  }

  @override
  Future<Uint8List> wrapAsk(Uint8List wrapKey, Uint8List askSecret) async {
    await _init();
    return e2EeArchiveWrapAsk(wrapKey: wrapKey, askSecret: askSecret);
  }

  @override
  Future<Uint8List> unwrapAsk(Uint8List wrapKey, Uint8List wrapped) async {
    await _init();
    return e2EeArchiveUnwrapAsk(wrapKey: wrapKey, wrapped: wrapped);
  }

  @override
  Future<Uint8List> wrapAk(Uint8List wrapKey, Uint8List archiveKey) async {
    await _init();
    return e2EeArchiveWrapKey(wrapKey: wrapKey, archiveKey: archiveKey);
  }

  @override
  Future<Uint8List> unwrapAk(Uint8List wrapKey, Uint8List wrapped) async {
    await _init();
    return e2EeArchiveUnwrapKey(wrapKey: wrapKey, wrapped: wrapped);
  }

  @override
  Future<Uint8List> askPublicOf(Uint8List askSecret) async {
    await _init();
    return (await e2EeAskImport(secret: askSecret)).public;
  }
}

/// Why a recovery or link step failed. [code] is stable; the UI maps it to a
/// localized sentence.
class E2eeIdentityException implements Exception {
  const E2eeIdentityException(this.code);

  /// The phrase is not 12 words from the list (a legacy freehand phrase cannot
  /// derive a key either).
  static const badPhraseFormat = 'bad_phrase_format';

  /// Well-formed, but it does not open the stored backup (or the server did not
  /// recognise it as this account's phrase).
  static const wrongPhrase = 'wrong_phrase';

  /// The account has no phrase-wrapped backup yet.
  static const noBackup = 'no_backup';

  /// This device holds no ASK that matches the account (cannot back up or approve).
  static const notHolder = 'not_holder';

  /// The recovered or transferred key is not this account's signing key.
  static const askMismatch = 'ask_mismatch';
  static const noAccount = 'no_account';
  static const signedOut = 'signed_out';
  static const linkDenied = 'link_denied';
  static const linkExpired = 'link_expired';
  static const linkInvalid = 'link_invalid';

  final String code;
  @override
  String toString() => 'E2eeIdentityException($code)';
}

/// A running device link seen from the NEW device.
class E2eeLinkSession {
  E2eeLinkSession._({
    required this.requestId,
    required this.uri,
    required this.expiresAt,
    required this.done,
    required void Function() cancel,
  }) : _cancel = cancel;

  final String requestId;

  /// The QR payload (login URI + this device's HPKE key and nonce).
  final String uri;
  final DateTime expiresAt;

  /// Completes when the key arrived and was adopted; errors with an
  /// [E2eeIdentityException] on denial, expiry or a bad transfer.
  final Future<void> done;
  final void Function() _cancel;

  void cancel() => _cancel();
}

/// Recovery and device link for the account signing key (docs/design/e2ee.html
/// 4.2, 8.1, 8.2, 14). Logic only: no widgets, no Convex outside [ChatApi].
///
/// The key material:
///  * ASK (Ed25519 secret) lives in the keystore of every device of the account.
///  * AK (256-bit archive key) too, under meta [archiveKeyMeta]; it is created
///    together with the ASK ([provisionArchiveKey]).
///  * Recovery: wrapKey = HKDF(phrase) wraps ASK and AK into `e2eeAccounts`.
///  * Link: the approving device HPKE-seals {ASK, AK} to the new device's key
///    ([sealTransferFor]); the server only relays the blob.
///
/// Every path that installs a key verifies it against the account's public ASK
/// BEFORE anything is written locally ([_adopt]).
class E2eeIdentity {
  E2eeIdentity({
    required this.e2ee,
    required this.api,
    required this.userId,
    this.onAdopted,
    E2eeArchiveCrypto? crypto,
    Random? random,
    int Function()? nowMs,
    this.deviceInfo = 'MonkeyHub',
  })  : crypto = crypto ?? const RustArchiveCrypto(),
        _random = random ?? Random.secure(),
        _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final E2ee e2ee;
  final ChatApi api;
  final String? Function() userId;

  /// Called after a key was installed and the credential issued, so the service
  /// can resume first run (registration, key packages).
  final Future<void> Function()? onAdopted;
  final E2eeArchiveCrypto crypto;
  final String deviceInfo;
  final Random _random;
  final int Function() _nowMs;

  /// The service registers itself here so UI that has no repository (the
  /// recovery gate, the profile screen) can re-wrap after a phrase rotation.
  static E2eeIdentity? active;

  static const archiveKeyMeta = 'app.archiveKey.v1';
  static const _transferVersion = 1;
  static const _linkLabel = 'mh-device-link-v1';

  // ---- archive key -------------------------------------------------------

  Future<Uint8List?> archiveKey() => e2ee.metaGet(archiveKeyMeta);

  /// Creates the AK once, next to the ASK (design 14). Idempotent.
  Future<Uint8List> provisionArchiveKey() async {
    final have = await archiveKey();
    if (have != null) return have;
    final ak = _newArchiveKey();
    await e2ee.metaPut(archiveKeyMeta, ak);
    return ak;
  }

  /// 32 bytes from the OS CSPRNG (what `generate_archive_key` does in Rust; no
  /// native call needed for a random key).
  Uint8List _newArchiveKey() => Uint8List.fromList(
        List<int>.generate(32, (_) => _random.nextInt(256)),
      );

  // ---- state -------------------------------------------------------------

  /// This device holds the secret that matches the account's public ASK.
  Future<bool> holdsAsk() async {
    final secret = await e2ee.exportAsk();
    if (secret == null) return false;
    final rec = await api.e2eeAccountRecovery();
    if (rec == null) return false;
    return _same(await crypto.askPublicOf(secret), rec.askPublic);
  }

  /// Whether the account has a phrase-wrapped backup on the server.
  Future<bool> hasPhraseBackup() async =>
      (await api.e2eeAccountRecovery())?.hasPhraseBackup ?? false;

  // ---- recovery phrase (design 14) ---------------------------------------

  /// Wraps this device's ASK (and AK) under the recovery phrase and stores the
  /// blobs. [rawPhrase] is what the user typed or the screen showed; the server
  /// checks it is the phrase that authorises password reset.
  Future<void> backUpWithPhrase(String rawPhrase) async {
    final canonical = normalizeRecoveryPhrase(rawPhrase);
    if (canonical == null) {
      throw const E2eeIdentityException(E2eeIdentityException.badPhraseFormat);
    }
    final secret = await e2ee.exportAsk();
    if (secret == null) {
      throw const E2eeIdentityException(E2eeIdentityException.notHolder);
    }
    final rec = await api.e2eeAccountRecovery();
    if (rec == null) {
      throw const E2eeIdentityException(E2eeIdentityException.noAccount);
    }
    if (!_same(await crypto.askPublicOf(secret), rec.askPublic)) {
      throw const E2eeIdentityException(E2eeIdentityException.notHolder);
    }
    final ak = await provisionArchiveKey();
    final wrapKey = await crypto.deriveWrapKey(canonical);
    final wrappedAsk = await crypto.wrapAsk(wrapKey, secret);
    final wrappedAk = await crypto.wrapAk(wrapKey, ak);
    try {
      await api.e2eeSetPhraseBackup(
        recoveryKeyHash: recoveryPhraseHash(canonical),
        wrappedAsk: wrappedAsk,
        wrappedAk: wrappedAk,
      );
    } catch (e) {
      if (e.toString().contains('E2EE_BAD_PHRASE')) {
        throw const E2eeIdentityException(E2eeIdentityException.wrongPhrase);
      }
      rethrow;
    }
  }

  /// After the account's phrase was replaced (profile screen or the gate): the
  /// server dropped the old blobs, so a device that holds the ASK wraps it under
  /// the new phrase. Best effort and silent: the Privacy row says "not backed
  /// up" if it did not happen.
  Future<void> rewrapAfterRotation(RecoveryPhrase phrase) async {
    try {
      if (await holdsAsk()) await backUpWithPhrase(phrase.canonical);
    } catch (e) {
      debugPrint('E2ee phrase re-wrap skipped: $e');
    }
  }

  /// [rewrapAfterRotation] for callers that have no service (the recovery gate,
  /// the profile screen). Does nothing, and never opens the keystore, unless
  /// Encrypted DMs is on and this platform can run it.
  static Future<void> rewrapIfEnabled(
    RecoveryPhrase phrase, {
    required ChatApi api,
    required String? Function() userId,
  }) async {
    if (!SettingsStore.instance.encryptedDms || !E2ee.isSupported) return;
    final id = active ??
        E2eeIdentity(e2ee: E2ee.instance, api: api, userId: userId);
    await id.rewrapAfterRotation(phrase);
  }

  /// Restore on a device that needs linking: unwrap the ASK with the phrase,
  /// check it is this account's key, then install it and resume first run.
  /// A wrong phrase fails before anything is written.
  Future<void> restoreWithPhrase(String rawPhrase) async {
    final canonical = normalizeRecoveryPhrase(rawPhrase);
    if (canonical == null) {
      throw const E2eeIdentityException(E2eeIdentityException.badPhraseFormat);
    }
    final rec = await api.e2eeAccountRecovery();
    if (rec == null) {
      throw const E2eeIdentityException(E2eeIdentityException.noAccount);
    }
    final wrappedAsk = rec.wrappedAsk;
    if (wrappedAsk == null) {
      throw const E2eeIdentityException(E2eeIdentityException.noBackup);
    }
    final wrapKey = await crypto.deriveWrapKey(canonical);
    Uint8List secret;
    try {
      secret = await crypto.unwrapAsk(wrapKey, wrappedAsk);
    } catch (_) {
      throw const E2eeIdentityException(E2eeIdentityException.wrongPhrase);
    }
    Uint8List? ak;
    final wrappedAk = rec.wrappedAk;
    if (wrappedAk != null) {
      try {
        ak = await crypto.unwrapAk(wrapKey, wrappedAk);
      } catch (_) {
        ak = null; // the ASK opened, so the phrase is right: carry on without AK
      }
    }
    await _adopt(secret, ak, expected: rec.askPublic);
  }

  // ---- device link: the NEW device (design 8.2) ---------------------------

  /// Starts a link: posts this device's HPKE key and a fresh nonce, returns the
  /// QR payload and a future that completes once an approving device delivered
  /// the key (and it was adopted).
  Future<E2eeLinkSession> startLink() async {
    final me = userId();
    if (me == null) {
      throw const E2eeIdentityException(E2eeIdentityException.signedOut);
    }
    final keys = await e2ee.ensureDeviceKeys();
    final nonce = Uint8List.fromList(
      List<int>.generate(32, (_) => _random.nextInt(256)),
    );
    final req = await api.e2eeCreateLinkRequest(
      deviceInfo: deviceInfo,
      hpkePublic: keys.hpkePub,
      nonce: nonce,
    );
    final uri = deviceLinkUri(
      requestId: req.requestId,
      hpkePublic: keys.hpkePub,
      nonce: nonce,
    );
    final done = Completer<void>();
    void Function()? cancelSub;
    var closed = false;
    Timer? timer;

    void finish([Object? error]) {
      if (closed) return;
      closed = true;
      timer?.cancel();
      cancelSub?.call();
      if (done.isCompleted) return;
      if (error == null) {
        done.complete();
      } else {
        done.completeError(error);
      }
    }

    final aad = _linkAad(req.requestId, nonce);
    var opening = false;
    cancelSub = await api.e2eeSubscribeLinkTransfer(
      requestId: req.requestId,
      onData: (status, sealed) async {
        if (closed || opening) return;
        switch (status) {
          case 'approved':
            if (sealed == null) return; // approved without keys: wait / expire
            opening = true;
            try {
              await _openAndAdopt(sealed, aad, me);
              try {
                await api.e2eeFinishLink(req.requestId);
              } catch (_) {} // the 3-minute sweep removes the row anyway
              finish();
            } catch (e) {
              finish(e);
            }
          case 'denied':
            finish(const E2eeIdentityException(E2eeIdentityException.linkDenied));
          case 'expired':
            finish(const E2eeIdentityException(E2eeIdentityException.linkExpired));
          case 'invalid':
          case 'consumed':
            finish(const E2eeIdentityException(E2eeIdentityException.linkInvalid));
        }
      },
      onError: (e) => finish(e),
    );
    // The row's own expiry, locally too: a subscription that never answers
    // must not leave the sheet waiting forever.
    final wait = req.expiresAt.difference(DateTime.now());
    timer = Timer(
      wait.isNegative ? Duration.zero : wait + const Duration(seconds: 2),
      () => finish(
        const E2eeIdentityException(E2eeIdentityException.linkExpired),
      ),
    );
    if (closed) cancelSub();
    return E2eeLinkSession._(
      requestId: req.requestId,
      uri: uri,
      expiresAt: req.expiresAt,
      done: done.future,
      cancel: () => finish(
        const E2eeIdentityException(E2eeIdentityException.linkInvalid),
      ),
    );
  }

  Future<void> _openAndAdopt(Uint8List sealed, Uint8List aad, String me) async {
    final rec = await api.e2eeAccountRecovery();
    if (rec == null) {
      throw const E2eeIdentityException(E2eeIdentityException.noAccount);
    }
    final E2eeOpenedSignal opened;
    try {
      // The sender's credential must chain to the account's public ASK, which
      // we take from the account row (the same trust the rest of phase 1 uses).
      opened = await e2ee.openSignal(
        sealed: sealed,
        aad: aad,
        pins: [E2eePinnedAsk(userId: me, askPub: rec.askPublic)],
      );
    } catch (_) {
      throw const E2eeIdentityException(E2eeIdentityException.linkInvalid);
    }
    if (opened.senderUserId != me) {
      throw const E2eeIdentityException(E2eeIdentityException.linkInvalid);
    }
    final t = _decodeTransfer(opened.payload);
    if (t == null) {
      throw const E2eeIdentityException(E2eeIdentityException.linkInvalid);
    }
    await _adopt(t.ask, t.ak, expected: rec.askPublic);
  }

  // ---- device link: the APPROVING device ----------------------------------

  /// Seals {ASK, AK} to the new device named in a scanned QR. Throws
  /// [E2eeIdentityException.notHolder] when this device does not hold the
  /// account key. Never returns the keys unsealed.
  Future<Uint8List> sealTransferFor(DeviceLinkQr qr) async {
    final hpke = qr.hpkePublic;
    final nonce = qr.nonce;
    if (hpke == null || nonce == null) {
      throw const E2eeIdentityException(E2eeIdentityException.linkInvalid);
    }
    final secret = await e2ee.exportAsk();
    if (secret == null || !await holdsAsk()) {
      throw const E2eeIdentityException(E2eeIdentityException.notHolder);
    }
    final ak = await provisionArchiveKey();
    return e2ee.sealSignal(
      targetHpkePub: Uint8List.fromList(hpke),
      plaintext: _encodeTransfer(secret, ak),
      aad: _linkAad(qr.requestId, Uint8List.fromList(nonce)),
    );
  }

  // ---- reset (design 14, last bullet) -------------------------------------

  /// New account signing key, no recovery. The server revokes this user's
  /// device rows; this device then registers again under the new key. Peers
  /// see the key change (safety numbers are a later phase); the event is
  /// recorded server side (`e2eeAccounts.resetAt`, `askVersion`).
  Future<void> resetEncryption() async {
    if (userId() == null) {
      throw const E2eeIdentityException(E2eeIdentityException.signedOut);
    }
    final pair = await e2ee.askGenerate();
    await api.e2eeResetAccount(pair.public);
    // Server first: if this fails nothing local changed. If the app dies between
    // the two, the device is simply "needs link" again and can reset again.
    await _install(pair.secret, _newArchiveKey());
    await onAdopted?.call();
  }

  // ---- install -----------------------------------------------------------

  /// Verifies [secret] is the account key BEFORE persisting anything.
  Future<void> _adopt(
    Uint8List secret,
    Uint8List? ak, {
    required Uint8List expected,
  }) async {
    final pub = await crypto.askPublicOf(secret);
    if (!_same(pub, expected)) {
      throw const E2eeIdentityException(E2eeIdentityException.askMismatch);
    }
    await _install(secret, ak);
    await onAdopted?.call();
  }

  Future<void> _install(Uint8List secret, Uint8List? ak) async {
    final me = userId();
    if (me == null) {
      throw const E2eeIdentityException(E2eeIdentityException.signedOut);
    }
    final pub = await e2ee.setAsk(secret);
    // Always re-issue: a credential left over from an older key would not chain
    // to this one.
    final cred = await e2ee.issueOwnCredential(userId: me, createdAt: _nowMs());
    await e2ee.installCredential(credential: cred, askPub: pub);
    if (ak != null) await e2ee.metaPut(archiveKeyMeta, ak);
  }

  // ---- wire format --------------------------------------------------------

  /// aad = "mh-device-link-v1" 0x00 requestId 0x00 nonce: binds the blob to
  /// this request and to the nonce that rode in the QR.
  static Uint8List _linkAad(String requestId, Uint8List nonce) =>
      Uint8List.fromList([
        ...utf8.encode(_linkLabel),
        0,
        ...utf8.encode(requestId),
        0,
        ...nonce,
      ]);

  /// [version] [askLen u16] [ask] [akLen u16] [ak]
  static Uint8List _encodeTransfer(Uint8List ask, Uint8List ak) {
    final b = BytesBuilder();
    b.addByte(_transferVersion);
    b.add([ask.length >> 8, ask.length & 0xff]);
    b.add(ask);
    b.add([ak.length >> 8, ak.length & 0xff]);
    b.add(ak);
    return b.toBytes();
  }

  static ({Uint8List ask, Uint8List? ak})? _decodeTransfer(Uint8List p) {
    try {
      if (p.length < 3 || p[0] != _transferVersion) return null;
      final askLen = (p[1] << 8) | p[2];
      var i = 3;
      if (askLen == 0 || p.length < i + askLen + 2) return null;
      final ask = Uint8List.sublistView(p, i, i + askLen);
      i += askLen;
      final akLen = (p[i] << 8) | p[i + 1];
      i += 2;
      if (p.length != i + akLen) return null;
      final ak = akLen == 0 ? null : Uint8List.sublistView(p, i, i + akLen);
      return (ask: Uint8List.fromList(ask), ak: ak == null ? null : Uint8List.fromList(ak));
    } catch (_) {
      return null;
    }
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d == 0;
  }

  @visibleForTesting
  static Uint8List encodeTransferForTest(Uint8List ask, Uint8List ak) =>
      _encodeTransfer(ask, ak);

  @visibleForTesting
  static Uint8List linkAadForTest(String requestId, Uint8List nonce) =>
      _linkAad(requestId, nonce);
}
