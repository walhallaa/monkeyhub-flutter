import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Keeps app-owned stores out of iCloud / iTunes / Time Machine backups and,
/// on iOS, sets the "until first unlock" protection class on a directory and
/// the files already inside it (native: `monkeyhub/fileProtection`).
///
/// No-op on every other platform (Android is covered by the backup rules in
/// the manifest). Never throws and never blocks the caller: fire and forget.
class FileProtection {
  FileProtection._();

  static const MethodChannel _channel = MethodChannel('monkeyhub/fileProtection');
  static final Set<String> _done = <String>{};

  /// Protects [path] once per launch. Call after the directory exists.
  static void protect(String path) {
    if (kIsWeb || !(Platform.isIOS || Platform.isMacOS)) return;
    if (!_done.add(path)) return;
    // Off the critical boot path: let the current frame and microtasks finish.
    Future<void>(() async {
      try {
        await _channel.invokeMethod<bool>('protectDirectory', path);
      } catch (_) {
        // Best effort. A failure here must never surface to the user.
      }
    });
  }
}
