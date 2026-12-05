import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Tells the native side whether to hide the app's content in the OS app
/// switcher (`monkeyhub/privacy`). iOS: SceneDelegate shows a blur cover while
/// inactive. Android 13+: `setRecentsScreenshotEnabled(false)`. Every other
/// platform (macOS included) has nothing to do, so this is a no-op there.
/// Never throws.
class SwitcherPrivacy {
  SwitcherPrivacy._();

  static const MethodChannel _channel = MethodChannel('monkeyhub/privacy');

  static void apply(bool hide) {
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return;
    _channel.invokeMethod<void>('setHideInSwitcher', hide).catchError((_) {});
  }
}
