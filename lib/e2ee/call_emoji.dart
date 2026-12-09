import 'dart:convert';

import 'package:crypto/crypto.dart';

/// The four emoji both phones of a sealed 1:1 call show (docs/design/e2ee.html
/// 11). Derived from the two DTLS fingerprint sets the media is keyed with, so
/// a man in the middle who swapped either key shows each side different emoji.
///
/// Pure: no I/O, no clock. The caller passes the `a=fingerprint` values of the
/// local and the remote SDP (see `E2eeCallSealer.sdpFingerprints`).
abstract final class CallEmoji {
  static const label = 'mh-call-emoji-v1';
  static const count = 4;

  /// 256 distinct single-code-point emoji (animals, plants, food, objects,
  /// vehicles, buildings), so one byte picks one with no bias.
  static final List<String> table = _build();

  static List<String> _build() {
    const ranges = <(int, int)>[
      (0x1F400, 0x1F43C), // animals
      (0x1F345, 0x1F37A), // food and drink
      (0x1F330, 0x1F344), // plants
      (0x1F380, 0x1F393), // party and school
      (0x1F3A0, 0x1F3C4), // fun and sport
      (0x1F680, 0x1F6A4), // vehicles
      (0x1F319, 0x1F320), // sky
      (0x1F32D, 0x1F32F), // street food
      (0x1F451, 0x1F453), // crown, hat, glasses
      (0x1F5FB, 0x1F5FF), // landmarks
      (0x1F3E0, 0x1F3E6), // buildings
    ];
    return List.unmodifiable([
      for (final (a, b) in ranges)
        for (var c = a; c <= b; c++) String.fromCharCode(c),
    ]);
  }

  /// The emoji for a call between a device with [localFingerprints] and one
  /// with [remoteFingerprints]. Null when either side has none (nothing to
  /// verify). Symmetric: swapping the two arguments gives the same result,
  /// which is what makes the caller's and the callee's views agree.
  static List<String>? derive(
    Iterable<String> localFingerprints,
    Iterable<String> remoteFingerprints,
  ) {
    final a = _side(localFingerprints);
    final b = _side(remoteFingerprints);
    if (a == null || b == null) return null;
    final sides = [a, b]..sort();
    final digest = sha256.convert(utf8.encode('$label\n${sides[0]}\n${sides[1]}'));
    return [for (var i = 0; i < count; i++) table[digest.bytes[i]]];
  }

  static String? _side(Iterable<String> fps) {
    final set = {
      for (final f in fps)
        if (f.trim().isNotEmpty) f.trim().toLowerCase(),
    }.toList()
      ..sort();
    return set.isEmpty ? null : set.join(',');
  }
}
