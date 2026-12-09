import 'dart:convert' show base64, base64Url;
import 'dart:io' show Directory, File, Platform;
import 'dart:math';

import 'package:convex_flutter/convex_flutter.dart'
    show
        E2EeEngine,
        E2eeCommit,
        E2eeCommitApplied,
        E2eeDecryptResult,
        E2eeDecrypted,
        E2eeDeviceKeys,
        E2eeEncryptItem,
        E2eeEncrypted,
        E2eeExternalJoin,
        E2eeHistoryKey,
        E2eeJoin,
        E2eeKeyPackage,
        E2eeKeyPair,
        E2eeMediaEncrypted,
        E2eeMediaLayout,
        E2eeMember,
        E2eeOpenedSignal,
        E2eePinnedAsk,
        e2EeAskGenerate,
        e2EeMediaDecryptSegmentTrimmed,
        e2EeMediaEncrypt,
        e2EeMediaGenerateKey,
        e2EeMediaLayout,
        ensureRustLibInitialized;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'e2ee_nse_stage.dart';
// Transitive today (via path_provider); the only way to ask iOS/macOS for an
// App Group container from Dart. Declared here rather than in pubspec.yaml so
// the lockfile does not move; promote it if a pub upgrade ever drops it.
// ignore: depend_on_referenced_packages
import 'package:path_provider_foundation/path_provider_foundation.dart';
import 'e2ee_int.dart';

export 'package:convex_flutter/convex_flutter.dart'
    show
        E2eeCommit,
        E2eeCommitApplied,
        E2eeDecryptResult,
        E2eeDecrypted,
        E2eeDeviceKeys,
        E2eeEncryptItem,
        E2eeEncrypted,
        E2eeExternalJoin,
        E2eeHistoryKey,
        E2eeJoin,
        E2eeKeyPackage,
        E2eeKeyPair,
        E2eeMediaEncrypted,
        E2eeMediaInfo,
        E2eeMediaLayout,
        E2eeMember,
        E2eeOpenedSignal,
        E2eePinnedAsk;

/// Thrown by every [E2ee] call on a platform that cannot run the native crypto
/// (web today, docs/design/e2ee.html section 5 and 23).
class E2eeUnsupportedException implements Exception {
  const E2eeUnsupportedException();
  @override
  String toString() => 'E2eeUnsupportedException: end-to-end encryption is '
      'not available on this platform';
}

/// Thrown when the platform could run E2EE but this install cannot keep a
/// keystore where its extensions read it (iOS/macOS without the App Group
/// container). Not cached: the next call tries again. Callers treat it like
/// "no keys on this device": nothing is registered, rooms stay plaintext.
class E2eeUnavailableException implements Exception {
  const E2eeUnavailableException();
  @override
  String toString() => 'E2eeUnavailableException: the App Group container '
      'is unavailable, so no keystore can be kept on this device';
}

/// Where the 32-byte keystore key lives. A seam so tests need no keychain.
abstract class E2eeKeyStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// The production [E2eeKeyStore]: secure storage, this-device-only and
/// available after first unlock (the same accessibility as `PushKey`, so a
/// notification extension can open the keystore while the phone is locked but
/// has been unlocked once since boot). Never synced or restored to another
/// handset, which is what makes the key "this device's".
class SecureE2eeKeyStore implements E2eeKeyStore {
  const SecureE2eeKeyStore();

  static const item = 'mh.e2ee.keystoreKey.v1';

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    mOptions: MacOsOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> read() => _storage.read(key: item);
  @override
  Future<void> write(String value) => _storage.write(key: item, value: value);
  @override
  Future<void> delete() => _storage.delete(key: item);
}

/// Loads, or makes once, the keystore key. Pure apart from the store.
class E2eeKeyring {
  E2eeKeyring(this.store, {Random? random}) : _random = random;

  final E2eeKeyStore store;
  final Random? _random;

  static const keyLength = 32;

  Future<Uint8List> loadOrCreate() async {
    final stored = await store.read();
    final existing = stored == null ? null : _decode(stored);
    if (existing != null) return existing;
    // A stored value that does not decode to 32 bytes is corrupt. Replacing it
    // makes any keystore it protected unreadable, and the engine then refuses
    // to open it loudly (wrong key), which is the honest failure; silently
    // keeping a bad key would fail the same way every launch.
    final rnd = _random ?? Random.secure();
    final key = Uint8List.fromList(
      List<int>.generate(keyLength, (_) => rnd.nextInt(256)),
    );
    await store.write(_encode(key));
    return key;
  }

  Future<void> clear() => store.delete();

  static String _encode(Uint8List k) => base64Url.encode(k).replaceAll('=', '');

  static Uint8List? _decode(String s) {
    try {
      final raw = base64Url.decode(base64Url.normalize(s));
      return raw.length == keyLength ? Uint8List.fromList(raw) : null;
    } catch (_) {
      return null;
    }
  }
}

/// The App Group both the app and its extensions are entitled to (see
/// `ios/Shared/ShareGroup.swift`; same string in both entitlements files).
const e2eeAppGroup = 'group.com.walhallaa.monkeyhub';

/// The ONLY thing app code calls for end-to-end encryption.
///
/// Every method is a Future and runs on a Rust worker thread, never the UI
/// isolate. The engine opens lazily on first use: the keystore key comes from
/// secure storage, the file from [_directory]. Web reports
/// [isSupported] == false and every method throws [E2eeUnsupportedException];
/// nothing throws at import or construction.
///
/// Group ids, epochs and key material are plain `Uint8List` / `int`. Pinned
/// account signing keys travel with each call that verifies credentials.
class E2ee {
  E2ee._()
      : _supported = isSupported,
        _keyring = E2eeKeyring(const SecureE2eeKeyStore()),
        _directory = _defaultDirectory,
        _opener = E2EeEngine.open,
        _init = ensureRustLibInitialized,
        _nativeKey = _handKeyToNative;

  /// Tests: every collaborator injected.
  @visibleForTesting
  E2ee.test({
    required bool supported,
    required E2eeKeyStore keyStore,
    required Future<Directory> Function() directory,
    required Future<E2EeEngine> Function({
      required String path,
      required List<int> dbKey,
    }) opener,
    Future<void> Function()? init,
    Random? random,
    Future<void> Function(Uint8List? key)? nativeKey,
  })  : _supported = supported,
        _keyring = E2eeKeyring(keyStore, random: random),
        _directory = directory,
        _opener = opener,
        _init = init ?? (() async {}),
        _nativeKey = nativeKey;

  static final E2ee instance = E2ee._();

  /// False on web; true where the native library exists.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  /// Keystore file name inside the keystore directory.
  static const fileName = 'keystore.sqlite';

  final bool _supported;
  final E2eeKeyring _keyring;
  final Future<Directory> Function() _directory;
  final Future<E2EeEngine> Function({
    required String path,
    required List<int> dbKey,
  }) _opener;
  final Future<void> Function() _init;

  /// Hands the keystore key to native code (null = forget it), so the
  /// notification extensions can open the keystore while the app is dead.
  /// Null in tests.
  final Future<void> Function(Uint8List? key)? _nativeKey;

  /// Plaintexts a notification extension already decrypted (e2ee_nse_stage.dart).
  late final E2eeNseStage _stage = E2eeNseStage(
    get: (n) async => (await _open()).metaGet(name: n),
    put: (n, v) async => (await _open()).metaPut(name: n, value: v),
  );

  static const _keyChannel = MethodChannel('monkeyhub/e2eeKey');

  /// iOS, macOS, Android only. Every launch (like `PushKey`), so a keychain or
  /// Keystore item that went missing is restored. Never throws.
  static Future<void> _handKeyToNative(Uint8List? key) async {
    if (kIsWeb ||
        !(defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      return;
    }
    try {
      if (key == null) {
        await _keyChannel.invokeMethod<void>('clear');
      } else {
        await _keyChannel.invokeMethod<void>('setKey', base64.encode(key));
      }
    } catch (e) {
      debugPrint('E2ee: native keystore key hand-off failed: $e');
    }
  }

  Future<E2EeEngine>? _engine;

  /// iOS/macOS: the App Group container, so the notification and share
  /// extensions can open the same keystore (needs the group on every App ID).
  /// No fallback there: a keystore outside the group is one the extensions can
  /// never read, and it would be stranded the day the group appears. Without
  /// the container this throws [E2eeUnavailableException]; the device then
  /// never registers keys, so its rooms simply stay plaintext. Android: the
  /// app-private files dir. Windows/Linux: application support.
  static Future<Directory> _defaultDirectory() async {
    Directory base;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      String? group;
      try {
        group = await PathProviderFoundation()
            .getContainerPath(appGroupIdentifier: e2eeAppGroup);
      } catch (e) {
        debugPrint('E2ee: App Group lookup failed: $e');
      }
      if (group == null) throw const E2eeUnavailableException();
      base = Directory(group);
    } else {
      base = await getApplicationSupportDirectory();
    }
    final dir = Directory(_join(base.path, 'e2ee'));
    await dir.create(recursive: true);
    return dir;
  }

  static String _join(String a, String b) => '$a${Platform.pathSeparator}$b';

  Future<E2EeEngine> _open() {
    if (!_supported) throw const E2eeUnsupportedException();
    return _engine ??= _doOpen().catchError((Object e) {
      _engine = null; // let the next call retry instead of caching the failure
      throw e;
    });
  }

  Future<E2EeEngine> _doOpen() async {
    await _init();
    final key = await _keyring.loadOrCreate();
    final dir = await _directory();
    final engine = await _opener(path: _join(dir.path, fileName), dbKey: key);
    await _nativeKey?.call(key);
    return engine;
  }

  /// Opens the keystore now (idempotent); everything else calls this lazily.
  Future<void> ensureOpen() => _open();

  /// Sign-out / account deletion: closes the engine, deletes the keystore
  /// files and the keystore key. The next call starts from nothing.
  Future<void> wipe() async {
    if (!_supported) return;
    final pending = _engine;
    _engine = null;
    if (pending != null) {
      try {
        (await pending).dispose();
      } catch (_) {}
    }
    try {
      final dir = await _directory();
      for (final suffix in const ['', '-wal', '-shm']) {
        final f = File(_join(dir.path, '$fileName$suffix'));
        if (await f.exists()) await f.delete();
      }
    } catch (e) {
      debugPrint('E2ee: wiping the keystore files failed: $e');
    }
    _stage.clear();
    await _nativeKey?.call(null);
    await _keyring.clear();
  }

  // ---- keystore meta ----------------------------------------------------

  /// Small named blobs inside the encrypted keystore (group id maps, queues).
  Future<Uint8List?> metaGet(String name) async =>
      (await _open()).metaGet(name: name);
  Future<void> metaPut(String name, Uint8List value) async =>
      (await _open()).metaPut(name: name, value: value);

  // ---- identity ---------------------------------------------------------

  Future<E2eeDeviceKeys> ensureDeviceKeys() async =>
      (await _open()).ensureDeviceKeys();
  Future<E2eeDeviceKeys> deviceKeys() async => (await _open()).deviceKeys();

  /// A fresh account signing key pair (not stored; pass the secret to [setAsk]).
  Future<E2eeKeyPair> askGenerate() async {
    if (!_supported) throw const E2eeUnsupportedException();
    await _init();
    return e2EeAskGenerate();
  }

  /// Stores the account signing key secret; returns its public half.
  Future<Uint8List> setAsk(Uint8List askSecret) async =>
      (await _open()).setAsk(askSecret: askSecret);
  Future<Uint8List?> exportAsk() async => (await _open()).exportAsk();

  Future<Uint8List> signCredentialForDevice({
    required String userId,
    required Uint8List deviceSigPub,
    required Uint8List deviceHpkePub,
    required int createdAt,
  }) async => (await _open()).signCredentialForDevice(
    userId: userId,
    deviceSigPub: deviceSigPub,
    deviceHpkePub: deviceHpkePub,
    createdAt: p64(createdAt),
  );

  Future<Uint8List> issueOwnCredential({
    required String userId,
    required int createdAt,
  }) async => (await _open()).issueOwnCredential(
    userId: userId,
    createdAt: p64(createdAt),
  );

  Future<void> installCredential({
    required Uint8List credential,
    required Uint8List askPub,
  }) async => (await _open()).installCredential(
    credential: credential,
    askPub: askPub,
  );

  Future<Uint8List?> ownCredential() async => (await _open()).ownCredential();

  // ---- signals ----------------------------------------------------------

  Future<Uint8List> sealSignal({
    required Uint8List targetHpkePub,
    required Uint8List plaintext,
    required Uint8List aad,
  }) async => (await _open()).sealSignal(
    targetHpkePub: targetHpkePub,
    plaintext: plaintext,
    aad: aad,
  );

  Future<E2eeOpenedSignal> openSignal({
    required Uint8List sealed,
    required Uint8List aad,
    required List<E2eePinnedAsk> pins,
  }) async => (await _open()).openSignal(
    sealed: sealed,
    aad: aad,
    pinned: pins,
  );

  // ---- key packages -----------------------------------------------------

  Future<List<E2eeKeyPackage>> generateKeyPackages({
    required int count,
    required int suite,
  }) async => (await _open()).generateKeyPackages(count: count, suite: suite);

  Future<E2eeKeyPackage> generateLastResortKeyPackage({
    required int suite,
  }) async => (await _open()).generateLastResortKeyPackage(suite: suite);

  // ---- groups -----------------------------------------------------------

  Future<List<Uint8List>> listGroups() async => (await _open()).listGroups();
  Future<bool> groupExists(Uint8List groupId) async =>
      (await _open()).groupExists(groupId: groupId);
  Future<int> groupEpoch(Uint8List groupId) async =>
      i64(await (await _open()).groupEpoch(groupId: groupId));
  Future<List<E2eeMember>> groupMembers(Uint8List groupId) async =>
      (await _open()).groupMembers(groupId: groupId);

  Future<void> createGroup(Uint8List groupId, {required int suite}) async =>
      (await _open()).createGroup(groupId: groupId, suite: suite);
  Future<void> deleteGroup(Uint8List groupId) async =>
      (await _open()).deleteGroup(groupId: groupId);

  Future<E2eeCommit> addMembers({
    required Uint8List groupId,
    required List<Uint8List> keyPackages,
    required List<E2eePinnedAsk> pins,
  }) async => (await _open()).addMembers(
    groupId: groupId,
    keyPackages: keyPackages,
    pinned: pins,
  );

  Future<E2eeCommit> removeMembers({
    required Uint8List groupId,
    required List<int> leafIndices,
  }) async => (await _open()).removeMembers(
    groupId: groupId,
    leafIndices: leafIndices,
  );

  /// ONE commit that removes [leafIndices] and adds [keyPackages] (group
  /// maintenance). Removals apply first. Pending until merged or discarded;
  /// [E2eeCommit.groupInfo] is the GroupInfo to post with it.
  Future<E2eeCommit> changeMembers({
    required Uint8List groupId,
    required List<int> leafIndices,
    required List<Uint8List> keyPackages,
    required List<E2eePinnedAsk> pins,
  }) async => (await _open()).changeMembers(
    groupId: groupId,
    leafIndices: leafIndices,
    keyPackages: keyPackages,
    pinned: pins,
  );

  Future<E2eeCommit> selfUpdate(Uint8List groupId) async =>
      (await _open()).selfUpdate(groupId: groupId);

  /// Returns the new epoch.
  Future<int> mergePendingCommit(Uint8List groupId) async =>
      i64(await (await _open()).mergePendingCommit(groupId: groupId));
  Future<void> discardPendingCommit(Uint8List groupId) async =>
      (await _open()).discardPendingCommit(groupId: groupId);

  Future<Uint8List> exportGroupInfo(Uint8List groupId) async =>
      (await _open()).exportGroupInfo(groupId: groupId);

  Future<E2eeJoin> processWelcome({
    required Uint8List welcome,
    required List<E2eePinnedAsk> pins,
  }) async => (await _open()).processWelcome(welcome: welcome, pinned: pins);

  Future<E2eeExternalJoin> externalJoin({
    required Uint8List groupInfo,
    required List<E2eePinnedAsk> pins,
  }) async => (await _open()).externalJoin(groupInfo: groupInfo, pinned: pins);

  Future<E2eeCommitApplied> processCommit({
    required Uint8List groupId,
    required Uint8List commit,
    required List<E2eePinnedAsk> pins,
  }) async => (await _open()).processCommit(
    groupId: groupId,
    commit: commit,
    pinned: pins,
  );

  // ---- messages ---------------------------------------------------------

  Future<E2eeEncrypted> encrypt({
    required Uint8List groupId,
    required Uint8List plaintext,
    String? historyMessageId,
  }) async => (await _open()).encrypt(
    groupId: groupId,
    plaintext: plaintext,
    historyMessageId: historyMessageId,
  );

  Future<E2eeDecrypted> decrypt({
    required Uint8List groupId,
    required Uint8List ciphertext,
  }) async {
    final engine = await _open();
    await _stage.refresh();
    return _stage.lookup(ciphertext) ??
        await engine.decrypt(groupId: groupId, ciphertext: ciphertext);
  }

  /// Many messages in one keystore transaction (~40 us each vs ~90 single).
  Future<List<E2eeEncrypted>> encryptBatch({
    required Uint8List groupId,
    required List<E2eeEncryptItem> items,
  }) async => (await _open()).encryptBatch(groupId: groupId, items: items);

  /// Many ciphertexts of ONE group in one keystore transaction; one result
  /// each, in order, a bad one fails alone. Use for every multi-row decrypt.
  Future<List<E2eeDecryptResult>> decryptBatch({
    required Uint8List groupId,
    required List<Uint8List> ciphertexts,
  }) async {
    final engine = await _open();
    await _stage.refresh();
    // Messages the notification extension already decrypted come from its
    // staged copy (their keys are spent); the rest go to the engine in order.
    final out = List<E2eeDecryptResult?>.filled(ciphertexts.length, null);
    final rest = <int>[];
    for (var i = 0; i < ciphertexts.length; i++) {
      final hit = _stage.lookup(ciphertexts[i]);
      if (hit != null) {
        out[i] = E2eeDecryptResult(ok: hit);
      } else {
        rest.add(i);
      }
    }
    if (rest.isNotEmpty) {
      final res = await engine.decryptBatch(
        groupId: groupId,
        ciphertexts: [for (final i in rest) ciphertexts[i]],
      );
      for (var k = 0; k < rest.length; k++) {
        out[rest[k]] = k < res.length
            ? res[k]
            : const E2eeDecryptResult(error: 'missing result');
      }
    }
    return [for (final r in out) r!];
  }

  Future<E2eeHistoryKey> exportHistoryKey(Uint8List groupId) async =>
      (await _open()).exportHistoryKey(groupId: groupId);

  // ---- media (docs/design/e2ee.html 12) ---------------------------------
  //
  // Pure functions of their arguments (no keystore, no group), so they only
  // need the native library loaded. Instance methods so a test double can stand
  // in for the native crypto.

  Future<void> _mediaReady() async {
    if (!_supported) throw const E2eeUnsupportedException();
    await _init();
  }

  /// A fresh random 256-bit file key (OS CSPRNG, in Rust).
  Future<Uint8List> mediaGenerateKey() async {
    await _mediaReady();
    return e2EeMediaGenerateKey();
  }

  /// Chunked AEAD of a whole file: header, 64 KiB segments, Padme padding.
  /// The blob is what gets uploaded; `info` goes inside the message ct.
  Future<E2eeMediaEncrypted> mediaEncrypt({
    required Uint8List key,
    required Uint8List plaintext,
  }) async {
    await _mediaReady();
    return e2EeMediaEncrypt(key: key, plaintext: plaintext);
  }

  /// Blob geometry for a plaintext of [plainLen] bytes.
  Future<E2eeMediaLayout> mediaLayout(int plainLen) async {
    await _mediaReady();
    return e2EeMediaLayout(plainLen: p64(plainLen));
  }

  /// Opens segment [index] alone and strips Padme zeros from the last one.
  /// [header] is the first 8 bytes of the stored blob. Throws on a wrong key
  /// or a segment that was altered, reordered or cut.
  Future<Uint8List> mediaDecryptSegment({
    required Uint8List key,
    required Uint8List header,
    required int plainLen,
    required int index,
    required Uint8List segmentCt,
  }) async {
    await _mediaReady();
    return e2EeMediaDecryptSegmentTrimmed(
      key: key,
      header: header,
      plainLen: p64(plainLen),
      index: p64(index),
      segmentCt: segmentCt,
    );
  }
}
