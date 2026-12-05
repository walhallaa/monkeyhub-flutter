import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// This install's sealed-push key (docs/design/e2ee.html 10.1b).
///
/// 32 random bytes made once per install and account with [Random.secure], kept
/// in secure storage (this-device-only, so it never syncs or restores onto
/// another handset) and handed to native code over `monkeyhub/pushKey` BEFORE
/// it is uploaded, so the NSE / PushKit handler / CallFcmService can open every
/// envelope the server seals under it. Wiped on sign-out and account deletion;
/// the next sign-in makes a new one.
///
/// Never throws. Web, Windows and Linux have no sealed push and skip entirely.
class PushKey {
  PushKey._();

  static const _item = 'mh.pushKey.v1';
  static const _channel = MethodChannel('monkeyhub/pushKey');

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    mOptions: MacOsOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.macOS);

  static Future<String>? _inFlight;

  /// The key as unpadded base64url (the form the backend stores), after native
  /// code has accepted it; null when this platform cannot open sealed pushes.
  ///
  /// Null is deliberate when the native side is missing or refuses: uploading a
  /// key the device cannot use would make the server seal pushes it cannot
  /// open, and the person would see only the generic fallback banner.
  static Future<String?> ensureForUpload() async {
    if (!_supported) return null;
    try {
      return await (_inFlight ??= _load()).whenComplete(() => _inFlight = null);
    } catch (e) {
      debugPrint('PushKey: unavailable: $e');
      return null;
    }
  }

  static Future<String> _load() async {
    var stored = await _storage.read(key: _item);
    if (stored == null || !_valid(stored)) {
      final rnd = Random.secure();
      final bytes = Uint8List.fromList(
        List<int>.generate(32, (_) => rnd.nextInt(256)),
      );
      stored = base64Url.encode(bytes).replaceAll('=', '');
      await _storage.write(key: _item, value: stored);
    }
    // Native gets standard padded base64 of the 32 bytes; every launch, so a
    // keychain/Keystore item that went missing is restored from here.
    final raw = base64Url.decode(base64Url.normalize(stored));
    await _channel.invokeMethod<void>('setKey', base64.encode(raw));
    return stored;
  }

  static bool _valid(String s) {
    try {
      return base64Url.decode(base64Url.normalize(s)).length == 32;
    } catch (_) {
      return false;
    }
  }

  /// Sign-out / account deletion: native copy first, then the stored one.
  static Future<void> clear() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('clear');
    } on MissingPluginException {
      // No native side on this platform build.
    } catch (e) {
      debugPrint('PushKey: native clear failed: $e');
    }
    try {
      await _storage.delete(key: _item);
    } catch (e) {
      debugPrint('PushKey: clearing the stored key failed: $e');
    }
  }
}
