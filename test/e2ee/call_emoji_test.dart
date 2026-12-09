import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/e2ee/call_emoji.dart';

void main() {
  const a = ['sha-256 AA:BB:CC:01'];
  const b = ['sha-256 DD:EE:FF:02'];

  test('table is 256 distinct emoji', () {
    expect(CallEmoji.table.length, 256);
    expect(CallEmoji.table.toSet().length, 256);
  });

  test('caller and callee views agree', () {
    expect(CallEmoji.derive(a, b), CallEmoji.derive(b, a));
    expect(CallEmoji.derive(a, b)!.length, 4);
  });

  test('order and case within a side do not matter', () {
    const a2 = ['sha-256 AA:BB:CC:01', 'sha-384 11:22'];
    expect(
      CallEmoji.derive(a2, b),
      CallEmoji.derive(a2.reversed.map((e) => e.toLowerCase()), b),
    );
  });

  test('changing either fingerprint changes the result', () {
    final base = CallEmoji.derive(a, b);
    var differs = 0;
    for (var i = 0; i < 20; i++) {
      if (CallEmoji.derive(['sha-256 AA:BB:CC:0$i'], b).toString() !=
          base.toString()) {
        differs++;
      }
      if (CallEmoji.derive(a, ['sha-256 DD:EE:FF:0$i']).toString() !=
          base.toString()) {
        differs++;
      }
    }
    // One of 20 per side equals the original; the rest must differ.
    expect(differs, greaterThanOrEqualTo(36));
  });

  test('a swapped key shows each side different emoji', () {
    const mitm = ['sha-256 66:66'];
    expect(CallEmoji.derive(a, mitm), isNot(CallEmoji.derive(b, mitm)));
  });

  test('nothing to verify yields null', () {
    expect(CallEmoji.derive(const [], b), isNull);
    expect(CallEmoji.derive(a, const ['  ']), isNull);
  });
}
