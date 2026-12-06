import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/e2ee/e2ee_safety.dart';

import 'e2ee_fakes.dart';

Uint8List k(int n) => Uint8List.fromList(List.filled(32, n));

void main() {
  test('number is 60 digits, deterministic and symmetric', () {
    final a = E2eeSafety.number(myId: 'u1', myAsk: k(1), peerId: 'u2', peerAsk: k(2));
    final b = E2eeSafety.number(myId: 'u2', myAsk: k(2), peerId: 'u1', peerAsk: k(1));
    expect(a, b);
    expect(a, matches(RegExp(r'^\d{60}$')));
    expect(a, E2eeSafety.number(myId: 'u1', myAsk: k(1), peerId: 'u2', peerAsk: k(2)));
    expect(a, isNot(E2eeSafety.number(myId: 'u1', myAsk: k(1), peerId: 'u2', peerAsk: k(3))));
    expect(E2eeSafety.groups(a), hasLength(12));
  });

  test('TOFU pins first sight, then a changed key notices and clears verified', () async {
    final e = FakeE2ee();
    var now = 100;
    final s = E2eeSafety(e2ee: e, nowMs: () => now);
    expect(await s.observe('p', k(1)), SafetyObservation.firstSight);
    expect(await s.observe('p', k(1)), SafetyObservation.unchanged);
    expect(await s.isVerified('p'), isFalse);
    await s.setVerified('p', true);
    expect(await s.isVerified('p'), isTrue);
    expect(await s.hasChangeNotice('p'), isFalse);

    expect(await s.observe('p', k(2)), SafetyObservation.changed);
    expect(await s.isVerified('p'), isFalse);
    expect(await s.hasChangeNotice('p'), isTrue);
    // Raised once: the new key is the pin now.
    expect(await s.observe('p', k(2)), SafetyObservation.unchanged);
    expect(await s.hasChangeNotice('p'), isTrue);
    await s.acknowledgeChange('p');
    expect(await s.hasChangeNotice('p'), isFalse);
  });

  test('cannot verify a person never seen', () async {
    final s = E2eeSafety(e2ee: FakeE2ee());
    await s.setVerified('x', true);
    expect(await s.isVerified('x'), isFalse);
  });
}
