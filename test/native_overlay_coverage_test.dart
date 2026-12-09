import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A native control (the Liquid kit's real iOS views) is drawn above every
/// Flutter pixel. A Flutter overlay inserted straight into an [Overlay]
/// (a menu, a toast, a celebration) is above the pages but not a route, so
/// nothing tells the native layer it is there: the controls under it drew
/// over it (2026-12-09: header buttons over the hold menu, toasts, the
/// thread sheet). Each `OverlayEntry(` site must route its content through
/// one of the native-aware pieces, or say here why it needs none. Source
/// scan, so it covers overlays no widget test opens.
void main() {
  test('every Flutter overlay entry is native-aware', () {
    // What makes an overlay native-aware: NativeAbove / NativeOccluder cover
    // what they paint, OverlayModalScope blocks touches under a modal one,
    // BlurScrim covers the whole screen.
    final aware = RegExp(
      r'\b(NativeAbove|NativeOccluder|OverlayModalScope|BlurScrim)\b',
    );
    const exempt = {
      // The account page's own body, in its own nested Overlay: it is the
      // page, not something drawn above one.
      'lib/widgets/account_kit.dart',
      // Particles drawn where a deleted bubble was, inside the transcript,
      // for under a second. Covering its full-screen canvas would swap every
      // native control on screen for its stand-in, a worse flicker than a
      // particle passing under the header.
      'lib/widgets/dust_dissolve.dart',
    };
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path.contains('/generated/') || path.startsWith('lib/ui/native/')) {
        continue;
      }
      final src = f.readAsStringSync();
      if (!src.contains('OverlayEntry(')) continue;
      if (exempt.contains(path) || aware.hasMatch(src)) continue;
      missing.add(path);
    }
    expect(
      missing,
      isEmpty,
      reason:
          'These insert a Flutter OverlayEntry that native controls would '
          'draw over. Wrap what it paints in NativeAbove (or a modal one in '
          'OverlayModalScope), or exempt it here with the reason.',
    );
  });
}
