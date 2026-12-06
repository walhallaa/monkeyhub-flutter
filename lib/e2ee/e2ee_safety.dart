import 'dart:convert';

import 'package:crypto/crypto.dart' show sha512;
import 'package:flutter/foundation.dart';

import 'e2ee.dart';

/// What [E2eeSafety.observe] saw for one person's account signing key.
enum SafetyObservation { firstSight, unchanged, changed }

/// Safety numbers and verification (docs/design/e2ee.html 4.2, 15).
///
/// Number: per person, derived from both account signing keys (ASK), never from
/// a device, so adding a Mac does not change it. Each side is
/// `SHA-512(version || ASK || userId)` iterated 5200 times (each round hashes
/// the previous digest followed by the ASK, as Signal's displayable fingerprint
/// does), and the first 30 bytes become 30 digits (5 bytes each, mod 100000).
/// The two 30-digit halves are sorted lexicographically and joined, so both
/// people see the same 60 digits whoever asks. Decision recorded here and in
/// the design doc: hash iteration over HKDF because the iteration cost is the
/// brute-force guard for a short number.
///
/// State lives in keystore meta, on this device only:
///  - `app.safety.pin.<user>`   the ASK first seen (TOFU), re-pinned on change
///  - `app.safety.ver.<user>`   the ASK the person was verified against
///  - `app.safety.chg.<user>`   ms timestamp of an unacknowledged change
class E2eeSafety extends ChangeNotifier {
  E2eeSafety({required this.e2ee, int Function()? nowMs})
      : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final E2ee e2ee;
  final int Function() _nowMs;

  static const _version = 0;
  static const _iterations = 5200;

  static String _pin(String u) => 'app.safety.pin.$u';
  static String _ver(String u) => 'app.safety.ver.$u';
  static String _chg(String u) => 'app.safety.chg.$u';

  /// 30 digits for one person.
  static String halfNumber(String userId, Uint8List ask) {
    final id = utf8.encode(userId);
    var h = sha512.convert([_version, 0, ...ask, ...id]).bytes;
    for (var i = 0; i < _iterations; i++) {
      h = sha512.convert([...h, ...ask]).bytes;
    }
    final b = StringBuffer();
    for (var c = 0; c < 6; c++) {
      var n = 0;
      for (var k = 0; k < 5; k++) {
        n = (n * 256 + h[c * 5 + k]) % 100000;
      }
      b.write(n.toString().padLeft(5, '0'));
    }
    return b.toString();
  }

  /// The 60-digit number for two people. Symmetric in its arguments.
  static String number({
    required String myId,
    required Uint8List myAsk,
    required String peerId,
    required Uint8List peerAsk,
  }) {
    final halves = [halfNumber(myId, myAsk), halfNumber(peerId, peerAsk)]..sort();
    return halves.join();
  }

  /// Twelve groups of five, for display.
  static List<String> groups(String number) => [
        for (var i = 0; i + 5 <= number.length; i += 5) number.substring(i, i + 5),
      ];

  static bool _same(Uint8List? a, Uint8List? b) =>
      a != null && b != null && listEquals(a, b);

  Future<Uint8List?> _get(String name) async {
    final v = await e2ee.metaGet(name);
    return v == null || v.isEmpty ? null : v;
  }

  /// Pins [ask] the first time, and flags a change (clearing verified) when it
  /// differs from the pin. A changed key becomes the new pin, so the notice is
  /// raised once and then waits for [acknowledgeChange].
  Future<SafetyObservation> observe(String peerId, Uint8List ask) async {
    final pin = await _get(_pin(peerId));
    if (pin == null) {
      await e2ee.metaPut(_pin(peerId), ask);
      return SafetyObservation.firstSight;
    }
    if (_same(pin, ask)) return SafetyObservation.unchanged;
    await e2ee.metaPut(_pin(peerId), ask);
    await e2ee.metaPut(_ver(peerId), Uint8List(0));
    await e2ee.metaPut(
      _chg(peerId),
      Uint8List.fromList(utf8.encode('${_nowMs()}')),
    );
    notifyListeners();
    return SafetyObservation.changed;
  }

  Future<Uint8List?> pinnedAsk(String peerId) => _get(_pin(peerId));

  Future<bool> isVerified(String peerId) async {
    final pin = await _get(_pin(peerId));
    return _same(pin, await _get(_ver(peerId)));
  }

  Future<void> setVerified(String peerId, bool verified) async {
    final pin = await _get(_pin(peerId));
    if (verified && pin == null) return;
    await e2ee.metaPut(_ver(peerId), verified ? pin! : Uint8List(0));
    notifyListeners();
  }

  /// True while a change has been seen and not acknowledged.
  Future<bool> hasChangeNotice(String peerId) async =>
      await _get(_chg(peerId)) != null;

  Future<void> acknowledgeChange(String peerId) async {
    if (await _get(_chg(peerId)) == null) return;
    await e2ee.metaPut(_chg(peerId), Uint8List(0));
    notifyListeners();
  }
}
