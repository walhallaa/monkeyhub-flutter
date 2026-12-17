import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Above this the whole decode + parse runs in a background isolate. A 256 KB
/// CSV parses in a few milliseconds; a 20 MB one would drop frames.
const int kSheetComputeThreshold = 256 * 1024;

/// A delimited file, parsed. Rectangular: ragged rows are padded with empty
/// strings so the grid never has to ask "does this row have that column".
///
/// Everything needed to write the file back the way it came lives here too
/// (delimiter, line ending, BOM, trailing newline, encoding): an edited copy
/// of a `;`-separated, CRLF, Latin-1 export must not come back as a UTF-8
/// comma file that the sender's spreadsheet app then mis-reads.
class SheetData {
  SheetData({
    required this.rows,
    required this.columns,
    required this.delimiter,
    required this.eol,
    required this.bom,
    required this.latin1,
    required this.trailingNewline,
    required this.numericColumns,
  });

  /// Mutable: the editor writes cells in place.
  final List<List<String>> rows;
  int columns;
  final String delimiter;
  final String eol;
  final bool bom;
  final bool latin1;
  final bool trailingNewline;

  /// Per column: the sampled values were all numbers (right-aligned).
  final List<bool> numericColumns;

  /// Whether row 0 reads like a header: every cell non-empty and non-numeric,
  /// and at least one data row beneath to make it a header of something.
  bool get looksLikeHeader {
    if (rows.length < 2 || columns == 0) return false;
    for (final cell in rows[0]) {
      if (cell.trim().isEmpty || looksNumeric(cell)) return false;
    }
    return true;
  }
}

final RegExp _numberPattern =
    RegExp(r'^[+-]?(\d{1,3}(,\d{3})+|\d+)?(\.\d+)?([eE][+-]?\d+)?%?$');

/// "12", "-3.5", "1,204.50", "7%": right-aligned in the grid.
bool looksNumeric(String s) {
  final t = s.trim();
  if (t.isEmpty || t.length > 24) return false;
  final c = t.codeUnitAt(t.length - 1);
  // Cheap reject before the regex: a number ends in a digit or %.
  if ((c < 0x30 || c > 0x39) && c != 0x25) return false;
  return _numberPattern.hasMatch(t);
}

/// Decodes [bytes] to text. UTF-8 (BOM stripped), UTF-16 by BOM, and Latin-1
/// when the bytes are not valid UTF-8 (a Windows export is the usual source).
({String text, bool bom, bool latin1}) decodeSheetText(Uint8List bytes) {
  if (bytes.length >= 2) {
    final b0 = bytes[0], b1 = bytes[1];
    if ((b0 == 0xFF && b1 == 0xFE) || (b0 == 0xFE && b1 == 0xFF)) {
      final le = b0 == 0xFF;
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add(le ? bytes[i] | (bytes[i + 1] << 8) : (bytes[i] << 8) | bytes[i + 1]);
      }
      return (text: String.fromCharCodes(units), bom: true, latin1: false);
    }
  }
  var start = 0;
  var bom = false;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
    bom = true;
  }
  final view = start == 0 ? bytes : Uint8List.sublistView(bytes, start);
  try {
    return (text: utf8.decode(view), bom: bom, latin1: false);
  } on FormatException {
    return (text: latin1.decode(view), bom: false, latin1: true);
  }
}

/// Picks the delimiter from the first lines of [text]: the candidate that
/// splits every sampled line into the same number (> 1) of fields wins; ties
/// go to the one with more fields. `.tsv` / `.tab` skip the guess.
String sniffDelimiter(String text, {String? fileName}) {
  final lower = (fileName ?? '').toLowerCase();
  if (lower.endsWith('.tsv') || lower.endsWith('.tab')) return '\t';
  const candidates = [',', ';', '\t', '|'];
  final sample = text.length > 16384 ? text.substring(0, 16384) : text;
  final lines = <String>[];
  var inQuotes = false;
  var lineStart = 0;
  for (var i = 0; i < sample.length && lines.length < 12; i++) {
    final c = sample.codeUnitAt(i);
    if (c == 0x22) {
      inQuotes = !inQuotes;
    } else if (!inQuotes && (c == 0x0A || c == 0x0D)) {
      if (i > lineStart) lines.add(sample.substring(lineStart, i));
      lineStart = i + 1;
    }
  }
  if (lines.isEmpty && sample.isNotEmpty) lines.add(sample);
  var best = ',';
  var bestScore = -1;
  for (final cand in candidates) {
    final counts = [for (final l in lines) _countOutsideQuotes(l, cand)];
    if (counts.isEmpty) continue;
    final first = counts.first;
    if (first == 0) continue;
    final consistent = counts.every((c) => c == first);
    final score = (consistent ? 100000 : 0) +
        counts.reduce((a, b) => a < b ? a : b) * 10 +
        first;
    if (score > bestScore) {
      bestScore = score;
      best = cand;
    }
  }
  return best;
}

int _countOutsideQuotes(String line, String delim) {
  var n = 0;
  var inQuotes = false;
  final d = delim.codeUnitAt(0);
  for (var i = 0; i < line.length; i++) {
    final c = line.codeUnitAt(i);
    if (c == 0x22) {
      inQuotes = !inQuotes;
    } else if (!inQuotes && c == d) {
      n++;
    }
  }
  return n;
}

/// RFC 4180 parse with the forgiving bits real files need: `\r\n`, `\n` and
/// lone `\r` all end a row; a quote only opens a field when it is the field's
/// first character; a doubled quote inside quotes is a literal quote.
///
/// A hand loop over code units rather than the `csv` package's row objects:
/// at 100k x 10 it is the difference between ~150 ms and a second, and the
/// grid needs plain `List<String>` anyway.
List<List<String>> parseDelimited(String text, String delimiter) {
  final rows = <List<String>>[];
  final n = text.length;
  final d = delimiter.codeUnitAt(0);
  var row = <String>[];
  var i = 0;
  while (i < n) {
    if (text.codeUnitAt(i) == 0x22) {
      final buf = StringBuffer();
      i++;
      var segStart = i;
      var closed = false;
      while (i < n) {
        if (text.codeUnitAt(i) == 0x22) {
          if (i + 1 < n && text.codeUnitAt(i + 1) == 0x22) {
            buf.write(text.substring(segStart, i + 1));
            i += 2;
            segStart = i;
            continue;
          }
          buf.write(text.substring(segStart, i));
          i++;
          closed = true;
          break;
        }
        i++;
      }
      if (!closed) buf.write(text.substring(segStart, n));
      // Junk between the closing quote and the delimiter is kept verbatim.
      final tail = i;
      while (i < n) {
        final c = text.codeUnitAt(i);
        if (c == d || c == 0x0A || c == 0x0D) break;
        i++;
      }
      if (i > tail) buf.write(text.substring(tail, i));
      row.add(buf.toString());
    } else {
      final start = i;
      while (i < n) {
        final c = text.codeUnitAt(i);
        if (c == d || c == 0x0A || c == 0x0D) break;
        i++;
      }
      row.add(text.substring(start, i));
    }
    if (i >= n) {
      rows.add(row);
      row = <String>[];
      break;
    }
    final c = text.codeUnitAt(i);
    if (c == d) {
      i++;
      if (i >= n) {
        // A trailing delimiter ends on an empty last field.
        row.add('');
        rows.add(row);
        row = <String>[];
        break;
      }
    } else {
      rows.add(row);
      row = <String>[];
      if (c == 0x0D && i + 1 < n && text.codeUnitAt(i + 1) == 0x0A) {
        i += 2;
      } else {
        i++;
      }
    }
  }
  if (row.isNotEmpty) rows.add(row);
  return rows;
}

/// The first line ending in [text]: `\r\n`, `\n` or `\r`; `\n` when none.
String detectEol(String text) {
  final limit = text.length < 1 << 20 ? text.length : 1 << 20;
  for (var i = 0; i < limit; i++) {
    final c = text.codeUnitAt(i);
    if (c == 0x0A) return '\n';
    if (c == 0x0D) {
      return i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A
          ? '\r\n'
          : '\r';
    }
  }
  return '\n';
}

/// Decode, sniff and parse: the whole load, runnable in an isolate.
SheetData loadSheet(({Uint8List bytes, String fileName}) args) {
  final decoded = decodeSheetText(args.bytes);
  final text = decoded.text;
  final delimiter = sniffDelimiter(text, fileName: args.fileName);
  final rows = parseDelimited(text, delimiter);
  var columns = 0;
  for (final r in rows) {
    if (r.length > columns) columns = r.length;
  }
  for (final r in rows) {
    while (r.length < columns) {
      r.add('');
    }
  }
  final numeric = List<bool>.filled(columns, false);
  final sampleEnd = rows.length < 400 ? rows.length : 400;
  for (var c = 0; c < columns; c++) {
    var seen = 0, nums = 0;
    for (var r = 1; r < sampleEnd; r++) {
      final v = rows[r][c];
      if (v.isEmpty) continue;
      seen++;
      if (looksNumeric(v)) nums++;
    }
    numeric[c] = seen > 0 && nums == seen;
  }
  final last = text.isEmpty ? 0x0A : text.codeUnitAt(text.length - 1);
  return SheetData(
    rows: rows,
    columns: columns,
    delimiter: delimiter,
    eol: detectEol(text),
    bom: decoded.bom,
    latin1: decoded.latin1,
    trailingNewline: last == 0x0A || last == 0x0D,
    numericColumns: numeric,
  );
}

/// Loads off the UI isolate when the file is big enough to matter.
Future<SheetData> loadSheetAsync(Uint8List bytes, String fileName) {
  final args = (bytes: bytes, fileName: fileName);
  if (bytes.length > kSheetComputeThreshold) {
    return compute(loadSheet, args);
  }
  return Future.value(loadSheet(args));
}

/// One field, quoted only when it has to be.
String encodeField(String v, String delimiter) {
  final needs = v.contains(delimiter) ||
      v.contains('"') ||
      v.contains('\n') ||
      v.contains('\r') ||
      (v.isNotEmpty && (v.startsWith(' ') || v.endsWith(' ')));
  if (!needs) return v;
  return '"${v.replaceAll('"', '""')}"';
}

/// The file's bytes with the original delimiter, line ending, BOM and
/// trailing newline.
Uint8List encodeSheet(SheetData data) {
  final out = StringBuffer();
  final rows = data.rows;
  for (var r = 0; r < rows.length; r++) {
    final row = rows[r];
    for (var c = 0; c < row.length; c++) {
      if (c > 0) out.write(data.delimiter);
      out.write(encodeField(row[c], data.delimiter));
    }
    if (r < rows.length - 1 || data.trailingNewline) out.write(data.eol);
  }
  final text = out.toString();
  if (data.latin1 && text.codeUnits.every((u) => u < 256)) {
    return Uint8List.fromList(latin1.encode(text));
  }
  final body = utf8.encode(text);
  if (!data.bom) return Uint8List.fromList(body);
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...body]);
}

/// Spreadsheet column letters: 0 → A, 25 → Z, 26 → AA.
String columnLetters(int index) {
  var n = index;
  final out = <int>[];
  do {
    out.add(0x41 + n % 26);
    n = n ~/ 26 - 1;
  } while (n >= 0);
  return String.fromCharCodes(out.reversed);
}
