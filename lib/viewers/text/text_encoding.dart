import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

/// The encodings the text viewer reads and writes back.
///
/// Four is enough for what arrives in a chat: UTF-8 (nearly everything), the
/// two UTF-16 byte orders (Windows Notepad's "Unicode", .reg and .srt files,
/// PowerShell output) and Windows-1252 as the catch-all single-byte fallback
/// (a legacy Western file that is not valid UTF-8 is overwhelmingly that).
enum TextEncoding {
  utf8('UTF-8'),
  utf16le('UTF-16 LE'),
  utf16be('UTF-16 BE'),
  windows1252('Windows-1252');

  const TextEncoding(this.label);

  /// What the status line shows.
  final String label;
}

/// A file's line-ending convention, kept so an edited copy does not turn a
/// whole CRLF file into a one-line diff for whoever receives it.
enum LineEnding {
  lf('LF', '\n'),
  crlf('CRLF', '\r\n');

  const LineEnding(this.label, this.sequence);
  final String label;
  final String sequence;
}

/// Bytes decoded to text, plus everything [encodeText] needs to write the
/// same file shape back.
///
/// [text] always uses `\n`: the editor works on LF, and the original line
/// ending ([lineEnding]) is restored on export.
class DecodedText {
  const DecodedText({
    required this.text,
    required this.encoding,
    required this.hadBom,
    required this.lineEnding,
  });

  final String text;
  final TextEncoding encoding;

  /// Whether the file began with a byte order mark (kept on export).
  final bool hadBom;
  final LineEnding lineEnding;
}

/// Past this many bytes decoding goes through `compute()`: strict UTF-8 plus
/// line-ending normalisation of a few MB is tens of milliseconds, which is a
/// dropped frame or three on the UI isolate.
const int kTextDecodeIsolateThreshold = 256 * 1024;

/// [decodeText], off the UI isolate when the file is big enough to matter.
Future<DecodedText> decodeTextAsync(Uint8List bytes) {
  if (bytes.length > kTextDecodeIsolateThreshold) {
    return compute(decodeText, bytes);
  }
  return Future.value(decodeText(bytes));
}

/// Detects the encoding of [bytes] and decodes them.
///
/// Order: a BOM decides (UTF-8, UTF-16 LE/BE); otherwise UTF-16 when the NUL
/// pattern says so (BOM-less UTF-16 of Latin text is a NUL in every other
/// byte); otherwise strict UTF-8 (a file that decodes without a single error
/// is UTF-8 for all practical purposes, plain ASCII included); otherwise
/// Windows-1252.
DecodedText decodeText(Uint8List bytes) {
  TextEncoding encoding;
  var bom = false;
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    encoding = TextEncoding.utf8;
    bom = true;
    start = 3;
  } else if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    encoding = TextEncoding.utf16le;
    bom = true;
    start = 2;
  } else if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    encoding = TextEncoding.utf16be;
    bom = true;
    start = 2;
  } else {
    // The NUL sniff comes BEFORE the strict UTF-8 check: NUL is a perfectly
    // valid UTF-8 byte, so BOM-less UTF-16 of Latin text decodes "cleanly"
    // as UTF-8 full of U+0000.
    encoding = _sniffUtf16(bytes) ??
        (_isStrictUtf8(bytes) ? TextEncoding.utf8 : TextEncoding.windows1252);
  }

  final body =
      start == 0 ? bytes : Uint8List.sublistView(bytes, start, bytes.length);
  final String raw;
  switch (encoding) {
    case TextEncoding.utf8:
      // A BOM'd file may still be malformed further down; never throw at the
      // user for a viewer, show replacement characters instead.
      raw = utf8.decode(body, allowMalformed: true);
    case TextEncoding.utf16le:
      raw = _decodeUtf16(body, littleEndian: true);
    case TextEncoding.utf16be:
      raw = _decodeUtf16(body, littleEndian: false);
    case TextEncoding.windows1252:
      raw = _decodeWindows1252(body);
  }
  final ending = _detectLineEnding(raw);
  return DecodedText(
    text: _normalizeNewlines(raw),
    encoding: encoding,
    hadBom: bom,
    lineEnding: ending,
  );
}

/// The inverse of [decodeText]: [text] (LF) back to bytes in the original
/// shape, BOM and line endings included.
///
/// Windows-1252 cannot hold every character a user may type while editing;
/// those become `?` rather than failing the export.
Uint8List encodeText(
  String text, {
  TextEncoding encoding = TextEncoding.utf8,
  bool bom = false,
  LineEnding lineEnding = LineEnding.lf,
}) {
  final body = lineEnding == LineEnding.crlf ? text.replaceAll('\n', '\r\n') : text;
  switch (encoding) {
    case TextEncoding.utf8:
      final data = utf8.encode(body);
      if (!bom) return Uint8List.fromList(data);
      final out = Uint8List(data.length + 3);
      out[0] = 0xEF;
      out[1] = 0xBB;
      out[2] = 0xBF;
      out.setRange(3, out.length, data);
      return out;
    case TextEncoding.utf16le:
    case TextEncoding.utf16be:
      final le = encoding == TextEncoding.utf16le;
      final units = body.codeUnits;
      final offset = bom ? 2 : 0;
      final out = Uint8List(offset + units.length * 2);
      if (bom) {
        out[0] = le ? 0xFF : 0xFE;
        out[1] = le ? 0xFE : 0xFF;
      }
      for (var i = 0; i < units.length; i++) {
        final u = units[i];
        final lo = u & 0xFF, hi = u >> 8;
        out[offset + i * 2] = le ? lo : hi;
        out[offset + i * 2 + 1] = le ? hi : lo;
      }
      return out;
    case TextEncoding.windows1252:
      final out = Uint8List(body.length);
      var n = 0;
      for (final r in body.runes) {
        out[n++] = _encode1252(r);
      }
      return Uint8List.sublistView(out, 0, n);
  }
}

bool _isStrictUtf8(Uint8List bytes) {
  try {
    utf8.decode(bytes);
    return true;
  } on FormatException {
    return false;
  }
}

/// UTF-16 without a BOM: look at the first 4 KB and see which byte of each
/// pair is the NUL. Latin-script text puts it in the high byte (LE) or the
/// low byte (BE) of nearly every pair.
TextEncoding? _sniffUtf16(Uint8List bytes) {
  final n = bytes.length < 4096 ? bytes.length : 4096;
  if (n < 4) return null;
  var even = 0, odd = 0;
  for (var i = 0; i + 1 < n; i += 2) {
    if (bytes[i] == 0) even++;
    if (bytes[i + 1] == 0) odd++;
  }
  final pairs = n ~/ 2;
  if (odd > pairs * 0.3 && even < pairs * 0.05) return TextEncoding.utf16le;
  if (even > pairs * 0.3 && odd < pairs * 0.05) return TextEncoding.utf16be;
  return null;
}

String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
  final count = bytes.length ~/ 2;
  final units = Uint16List(count);
  for (var i = 0; i < count; i++) {
    final a = bytes[i * 2], b = bytes[i * 2 + 1];
    units[i] = littleEndian ? (b << 8) | a : (a << 8) | b;
  }
  return String.fromCharCodes(units);
}

/// 0x80..0x9F of Windows-1252, which Latin-1 leaves as C1 controls. The five
/// bytes Microsoft left undefined (81, 8D, 8F, 90, 9D) map to the matching
/// control code point, which is what browsers do.
const List<int> _cp1252High = [
  0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D, 0x017D, 0x008F,
  0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178,
];

String _decodeWindows1252(Uint8List bytes) {
  final units = Uint16List(bytes.length);
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    units[i] = (b >= 0x80 && b <= 0x9F) ? _cp1252High[b - 0x80] : b;
  }
  return String.fromCharCodes(units);
}

int _encode1252(int rune) {
  if (rune < 0x80 || (rune >= 0xA0 && rune <= 0xFF)) return rune;
  final i = _cp1252High.indexOf(rune);
  if (i >= 0) return 0x80 + i;
  return 0x3F; // '?'
}

/// CRLF when CRLF line breaks outnumber bare LF ones (a mixed file keeps its
/// majority convention).
LineEnding _detectLineEnding(String raw) {
  var crlf = 0, lf = 0;
  for (var i = raw.indexOf('\n'); i >= 0; i = raw.indexOf('\n', i + 1)) {
    if (i > 0 && raw.codeUnitAt(i - 1) == 0x0D) {
      crlf++;
    } else {
      lf++;
    }
  }
  return crlf > lf ? LineEnding.crlf : LineEnding.lf;
}

/// `\r\n` and lone `\r` (classic Mac) to `\n`.
String _normalizeNewlines(String raw) {
  if (!raw.contains('\r')) return raw;
  return raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
}
