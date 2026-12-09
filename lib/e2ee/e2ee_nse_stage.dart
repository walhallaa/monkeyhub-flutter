import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:convex_flutter/convex_flutter.dart' show E2eeDecrypted;
import 'package:crypto/crypto.dart' show sha256;
import 'e2ee_int.dart';

/// Messages a notification extension (iOS/macOS NSE, Android `CallFcmService`)
/// already decrypted (docs/design/e2ee.html 10.2 and 24).
///
/// An MLS message key is deleted the moment it is used, so when the extension
/// decrypts a push the app can never decrypt that ciphertext again. The
/// extension therefore parks the plaintext in the encrypted keystore, in the
/// SAME transaction as the decrypt (`MlsEngine::decrypt_staged`), as meta entry
/// `nse/e/<n>` and bumps `nse/seq`. This class imports those entries and answers
/// the facade's `decrypt` calls from them, keyed by sha256 of the ciphertext, so
/// `E2eeService` keeps its one decrypt path and its plain cache stays the only
/// place the app keeps text.
///
/// Ownership: the extension alone appends (`nse/seq`, `nse/e/n`); the app alone
/// writes `nse/cursor` and blanks entries at or below it. Nothing is written by
/// both, so there is no lock to take.
///
/// Entries are kept for [retain] imports' worth of history after being read: the
/// caller puts the text into its cache and flushes it a little later, and a
/// crash in between must not lose a message whose key is already spent.
class E2eeNseStage {
  E2eeNseStage({
    required Future<Uint8List?> Function(String name) get,
    required Future<void> Function(String name, Uint8List value) put,
    this.retain = 64,
  })  : _get = get,
        _put = put;

  final Future<Uint8List?> Function(String name) _get;
  final Future<void> Function(String name, Uint8List value) _put;

  /// Entries kept after the newest one, so a crash before the plain cache is
  /// flushed can still recover them on the next launch.
  final int retain;

  final Map<String, E2eeDecrypted> _byCt = {};
  int _seen = -1; // highest entry read into memory; -1 = nothing read this process

  static String key(List<int> ct) => sha256.convert(ct).toString();

  /// What the extension decrypted for exactly this ciphertext, if anything.
  E2eeDecrypted? lookup(List<int> ct) =>
      _byCt.isEmpty ? null : _byCt[key(ct)];

  /// Reads entries the extension appended since the last call. One small read
  /// when there is nothing new. Never throws: a failure just means the facade
  /// decrypts normally, which is right for every message the extension did not
  /// touch.
  Future<void> refresh() async {
    try {
      final seq = _u64(await _get('nse/seq'));
      if (seq == _seen) return;
      final cursor = _u64(await _get('nse/cursor'));
      for (var n = (_seen < cursor ? cursor : _seen) + 1; n <= seq; n++) {
        final raw = await _get('nse/e/$n');
        final parsed = raw == null ? null : _parse(raw);
        if (parsed != null) _byCt[parsed.$1] = parsed.$2;
      }
      _seen = seq;
      // Release the old ones: the cursor trails the newest by [retain].
      final next = seq - retain;
      if (next > cursor) {
        for (var n = cursor + 1; n <= next; n++) {
          await _put('nse/e/$n', Uint8List(0));
        }
        await _put('nse/cursor', _be64(next));
      }
    } catch (_) {}
  }

  /// Sign-out.
  void clear() {
    _byCt.clear();
    _seen = -1;
  }

  static int _u64(Uint8List? b) {
    if (b == null || b.length != 8) return 0;
    var v = 0;
    for (final x in b) {
      v = (v << 8) | x;
    }
    return v;
  }

  static Uint8List _be64(int v) {
    final out = Uint8List(8);
    for (var i = 7; i >= 0; i--) {
      out[i] = v & 0xff;
      v >>= 8;
    }
    return out;
  }

  /// `sha256(ct)[32] ‖ epoch u64 ‖ leaf u32 ‖ sender_len u32 ‖ sender ‖ plaintext`.
  static (String, E2eeDecrypted)? _parse(Uint8List r) {
    if (r.length < 48) return null;
    final bd = ByteData.sublistView(r);
    final slen = bd.getUint32(44);
    if (48 + slen > r.length) return null;
    final hash = [
      for (var i = 0; i < 32; i++) r[i].toRadixString(16).padLeft(2, '0'),
    ].join();
    return (
      hash,
      E2eeDecrypted(
        plaintext: Uint8List.fromList(r.sublist(48 + slen)),
        senderUserId: utf8.decode(r.sublist(48, 48 + slen), allowMalformed: true),
        senderLeafIndex: bd.getUint32(40),
        epoch: p64(bd.getUint64(32)),
      ),
    );
  }
}
