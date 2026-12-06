import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/e2ee/e2ee_nse_stage.dart';

Uint8List be(int v, int n) {
  final out = Uint8List(n);
  for (var i = n - 1; i >= 0; i--) {
    out[i] = v & 0xff;
    v >>= 8;
  }
  return out;
}

/// What `MlsEngine::decrypt_staged` writes.
Uint8List record(List<int> ct, String sender, String text) {
  final s = utf8.encode(sender);
  return Uint8List.fromList([
    ...sha256.convert(ct).bytes,
    ...be(3, 8),
    ...be(1, 4),
    ...be(s.length, 4),
    ...s,
    ...utf8.encode(text),
  ]);
}

void main() {
  test('imports what the extension staged, once, and answers by ciphertext', () async {
    final store = <String, Uint8List>{};
    final stage = E2eeNseStage(
      get: (n) async => store[n],
      put: (n, v) async => store[n] = v,
      retain: 2,
    );
    final ct1 = [1, 2, 3], ct2 = [4, 5, 6];
    expect(stage.lookup(ct1), isNull);
    store['nse/e/1'] = record(ct1, 'alice', '{"v":1,"t":"hi"}');
    store['nse/seq'] = be(1, 8);
    await stage.refresh();
    final hit = stage.lookup(ct1)!;
    expect(hit.senderUserId, 'alice');
    expect(hit.epoch, 3);
    expect(utf8.decode(hit.plaintext), '{"v":1,"t":"hi"}');
    expect(stage.lookup(ct2), isNull);
    // nothing past the retained window is released yet
    expect(store['nse/cursor'], isNull);
    store['nse/e/2'] = record(ct2, 'bob', 'x');
    store['nse/e/3'] = record([7], 'bob', 'y');
    store['nse/seq'] = be(3, 8);
    await stage.refresh();
    expect(stage.lookup(ct2)!.senderUserId, 'bob');
    // cursor trails seq by `retain`; released entries are blanked
    expect(store['nse/cursor'], be(1, 8));
    expect(store['nse/e/1'], isEmpty);
    expect(store['nse/e/2'], isNotEmpty);
    // a fresh process re-reads the retained tail (crash before the plain cache flushed)
    final again = E2eeNseStage(
      get: (n) async => store[n],
      put: (n, v) async => store[n] = v,
      retain: 2,
    );
    await again.refresh();
    expect(again.lookup(ct2), isNotNull);
    expect(again.lookup(ct1), isNull); // already released
  });

  test('a store failure never throws', () async {
    final stage = E2eeNseStage(
      get: (n) async => throw StateError('locked'),
      put: (n, v) async {},
    );
    await stage.refresh();
    expect(stage.lookup([1]), isNull);
  });
}
