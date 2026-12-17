import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/any_class_keychain.dart';
import '../ui/foundation/caps.dart';
import '../ui/foundation/channels.dart';

/// Persistent per-device identifier used to scope push tokens. Generated
/// once on first launch (RFC-4122 UUIDv4 via `Random.secure`), stashed in
/// the platform keychain, and read back on every subsequent launch.
/// Cleared on app uninstall; survives logout.
class DeviceIdentity {
  DeviceIdentity._();

  static const _storageKey = 'monkeyhub.device_id';
  static const _secretKey = 'monkeyhub.device_secret';

  // `first_unlock_this_device`, NOT the plugin default (`unlocked`) — the same
  // reasoning, and the same accessibility class, as [SessionStore]. A VoIP push
  // cold-starts the app while the phone is LOCKED, and this id is the FIRST
  // thing `_onAuthChange` reads: `CallService.attach`, `GroupCallService.attach`
  // and `SignalingService.start` all take it, and all three sit behind it in
  // one try block.
  //
  // Under `unlocked` that read throws `errSecInteractionNotAllowed (-25308)` on
  // a locked device, so the whole calling stack was skipped and the process
  // never recovered — `_repo.attach` sets `_repo.userId` immediately after, and
  // that permanently disarms the guard which would let the block re-run. A
  // capture shows exactly this: `CRITICAL: call stack attach failed`, then
  // silence. `PushManager.login` reads the same key and left `_deviceId` null
  // for the process lifetime, so VoIP tokens never uploaded either.
  //
  // SessionStore already fixed its half of this and documented why. This class
  // was the hole in that fix: the session restored fine on a locked cold start,
  // and then the device id failed one layer further down.
  //
  // Read through [AnyClassKeychain], because the id is not always under this
  // class. Installs from before it still hold it under `unlocked` — the plain
  // `write` that was meant to re-stamp it failed with errSecDuplicateItem on
  // every launch — and 1.3.105's settings migration then swept it into
  // `first_unlock`. A read that looked only here and under `unlocked` found
  // nothing, minted a new id and failed to write THAT too, on every launch:
  // no calling stack, no push registration, no problem reports.
  static const _storage = AnyClassKeychain(
    FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  );

  static final Random _random = Random.secure();

  static String? _cached;
  static String? _cachedSecret;

  /// Drop the process-lifetime cache. Tests only — [ensure] is memoised on
  /// purpose, which would otherwise make them order-dependent.
  @visibleForTesting
  static void resetCacheForTest() {
    _cached = null;
    _cachedSecret = null;
  }

  /// The id, read from whichever accessibility class holds it and moved into
  /// ours on the way (see [AnyClassKeychain.read]), or minted on first launch.
  ///
  /// A keychain failure propagates on purpose. "The item is unreadable right
  /// now" and "there is no item" must not collapse into the same answer here:
  /// swallowing the error would mint a fresh id and orphan the real one.
  /// Callers retry once the device is unlocked — see the resume path in
  /// `app.dart`.
  ///
  /// The mint's write replaces rather than adds, like every write through
  /// [AnyClassKeychain]. Safe here: by then every class has answered "nothing"
  /// without throwing, so there is no real id for it to replace.
  static Future<String> ensure() async {
    final cached = _cached;
    if (cached != null) return cached;
    final existing = await _storage.read(key: _storageKey);
    if (existing != null && existing.isNotEmpty) {
      _cached = existing;
      return existing;
    }
    final fresh = _mintUuidV4();
    await _storage.write(key: _storageKey, value: fresh);
    _cached = fresh;
    return fresh;
  }

  /// The per-install proof that this install owns [ensure]'s id: 32 random bytes
  /// as 64 lowercase hex chars, minted once and kept beside the id with the same
  /// keychain class and [AnyClassKeychain] handling, so it survives relaunch and
  /// sign-out exactly like the id does.
  ///
  /// The device id is not secret (peers see it in call rosters), so the sign-in
  /// mutations ask for this as well. Sent ONLY to those, never to any other
  /// call, and never shown or logged (`devicesecret` is a redactor denied key).
  /// A keychain failure propagates for the same reason as [ensure]: minting a
  /// new secret over an unreadable one would orphan the real one.
  static Future<String> ensureSecret() async {
    final cached = _cachedSecret;
    if (cached != null) return cached;
    final existing = await _storage.read(key: _secretKey);
    if (existing != null && existing.isNotEmpty) {
      _cachedSecret = existing;
      return existing;
    }
    final fresh = List<int>.generate(32, (_) => _random.nextInt(256))
        .map((x) => x.toRadixString(16).padLeft(2, '0'))
        .join();
    await _storage.write(key: _secretKey, value: fresh);
    _cachedSecret = fresh;
    return fresh;
  }

  static String _whisperKey(String userId) => 'monkeyhub.whisper_ready.$userId';

  /// Whether `whispers:markDeviceReady` already succeeded for [userId] on this
  /// install. The server flag lives on the (user, device) row, so it is keyed
  /// by user as well. A keychain failure reads as "not yet": the call is
  /// idempotent, so asking twice is harmless.
  static Future<bool> whisperReadyMarked(String userId) async {
    try {
      return await _storage.read(key: _whisperKey(userId)) == '1';
    } catch (_) {
      return false;
    }
  }

  static Future<void> setWhisperReadyMarked(String userId) async {
    try {
      await _storage.write(key: _whisperKey(userId), value: '1');
    } catch (_) {}
  }

  /// `"ios" | "ios-simulator" | "android" | "macos" | "windows" | "linux" | "web"`.
  /// iOS simulator is detected via the resolved-executable path — same
  /// trick used in `NativeCallHandler`. The backend uses this flag to
  /// skip APNs fanout for simulators (PushKit doesn't reach them) and
  /// to derive a friendly fallback label for the active-call pill when
  /// no deviceName is captured.
  static String platformTag() {
    if (kIsWeb) return 'web';
    if (Caps.iOS) {
      return Platform.resolvedExecutable.contains('/CoreSimulator/')
          ? 'ios-simulator'
          : 'ios';
    }
    if (Caps.android) return 'android';
    if (Caps.macOS) return 'macos';
    if (Caps.windows) return 'windows';
    if (Caps.linux) return 'linux';
    return Platform.operatingSystem;
  }

  static const MethodChannel _deviceChannel = Channels.device;

  /// Friendly fallback label used when no OS-provided deviceName is
  /// available — keeps the pill readable on every platform.
  static String friendlyPlatformLabel() => friendlyPlatformLabelFor(platformTag());

  /// The same mapping for a platform tag that came from somewhere else — a
  /// `userDevices` row belonging to one of this account's OTHER devices, which
  /// by definition cannot be read off this process.
  ///
  /// Not localized, and deliberately consistent with [friendlyPlatformLabel]:
  /// these are product names ("iPhone", "Mac"), and a device list that called
  /// the same hardware something different depending on which device you read
  /// it from would be worse than an untranslated one.
  static String friendlyPlatformLabelFor(String tag) {
    switch (tag) {
      case 'ios':
        return 'iPhone';
      case 'ios-simulator':
        return 'iOS Simulator';
      case 'android':
        return 'Android device';
      case 'macos':
        return 'Mac';
      case 'windows':
        return 'Windows PC';
      case 'linux':
        return 'Linux device';
      case 'web':
        return 'Browser';
      default:
        return 'another device';
    }
  }

  /// Human-readable name for THIS device. Source of truth:
  ///   - iOS: `UIDevice.current.name` (e.g., "Bob's iPhone")
  ///   - macOS: `Host.current().localizedName` (e.g., "Bob's MacBook Pro")
  ///   - Android: `Settings.Global.DEVICE_NAME` → `Build.MODEL`
  ///   - Other platforms: `Platform.localHostname` if non-empty
  /// Result is sanity-checked: empty / generic / hostname-like strings
  /// fall back to [friendlyPlatformLabel]. Captured at login so the
  /// backend can surface it in the "Move call here" pill.
  static Future<String> displayName() async {
    String? raw;
    try {
      if (kIsWeb) {
        raw = null; // no native device-name channel on web → 'Browser'
      } else if (Caps.iOS || Caps.android || Caps.macOS) {
        raw = await _deviceChannel.invokeMethod<String>('getDisplayName');
      } else if (Caps.windows || Caps.linux) {
        raw = Platform.localHostname;
      }
    } catch (_) {
      raw = null;
    }
    if (raw == null) return friendlyPlatformLabel();
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return friendlyPlatformLabel();
    // Reject pure-MAC patterns and hex-only strings (some Android OEMs
    // return raw hardware ids when DEVICE_NAME isn't set).
    if (RegExp(r'^[0-9a-fA-F:-]{8,}$').hasMatch(trimmed)) {
      return friendlyPlatformLabel();
    }
    return trimmed;
  }

  static String _mintUuidV4() {
    final b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // version 4
    b[8] = (b[8] & 0x3f) | 0x80; // variant 10
    String h(int i, int j) => b
        .sublist(i, j)
        .map((x) => x.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${h(0, 4)}-${h(4, 6)}-${h(6, 8)}-${h(8, 10)}-${h(10, 16)}';
  }
}
