import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/text/text_encoding.dart';

void main() {
  test('plain ASCII is UTF-8 without a BOM', () {
    final d = decodeText(Uint8List.fromList(utf8.encode('hello\nworld')));
    expect(d.encoding, TextEncoding.utf8);
    expect(d.hadBom, isFalse);
    expect(d.lineEnding, LineEnding.lf);
    expect(d.text, 'hello\nworld');
  });

  test('UTF-8 BOM is detected, stripped and restored', () {
    final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('héllo')]);
    final d = decodeText(bytes);
    expect(d.hadBom, isTrue);
    expect(d.text, 'héllo');
    expect(encodeText(d.text, encoding: d.encoding, bom: d.hadBom), bytes);
  });

  test('UTF-16 LE and BE with BOM round-trip', () {
    for (final le in [true, false]) {
      final enc = le ? TextEncoding.utf16le : TextEncoding.utf16be;
      final bytes = encodeText('Merhaba şğ 😀\nx',
          encoding: enc, bom: true, lineEnding: LineEnding.crlf);
      final d = decodeText(bytes);
      expect(d.encoding, enc);
      expect(d.hadBom, isTrue);
      expect(d.lineEnding, LineEnding.crlf);
      expect(d.text, 'Merhaba şğ 😀\nx');
      expect(
          encodeText(d.text,
              encoding: d.encoding, bom: d.hadBom, lineEnding: d.lineEnding),
          bytes);
    }
  });

  test('UTF-16 without a BOM is found by the NUL pattern', () {
    final le = encodeText('Some plain latin text, long enough to sniff.',
        encoding: TextEncoding.utf16le);
    final be = encodeText('Some plain latin text, long enough to sniff.',
        encoding: TextEncoding.utf16be);
    expect(decodeText(le).encoding, TextEncoding.utf16le);
    expect(decodeText(be).encoding, TextEncoding.utf16be);
    expect(decodeText(le).hadBom, isFalse);
  });

  test('invalid UTF-8 falls back to Windows-1252, table included', () {
    // "caf\xE9 \x80 \x93quoted\x94" is not valid UTF-8.
    final bytes = Uint8List.fromList(
        [...'caf'.codeUnits, 0xE9, 0x20, 0x80, 0x20, 0x93, ...'q'.codeUnits, 0x94]);
    final d = decodeText(bytes);
    expect(d.encoding, TextEncoding.windows1252);
    expect(d.text, 'café € \u201Cq\u201D');
    expect(encodeText(d.text, encoding: d.encoding), bytes);
  });

  test('1252 export replaces what it cannot hold', () {
    final out = encodeText('a😀b', encoding: TextEncoding.windows1252);
    expect(out, [0x61, 0x3F, 0x62]);
  });

  test('CRLF majority is detected, normalised and restored', () {
    final src = 'a\r\nb\r\nc\n';
    final d = decodeText(Uint8List.fromList(utf8.encode(src)));
    expect(d.lineEnding, LineEnding.crlf);
    expect(d.text, 'a\nb\nc\n');
    final back = encodeText(d.text, lineEnding: d.lineEnding);
    expect(utf8.decode(back), 'a\r\nb\r\nc\r\n');
  });

  test('lone CR becomes LF', () {
    final d = decodeText(Uint8List.fromList(utf8.encode('a\rb')));
    expect(d.text, 'a\nb');
  });

  test('empty file', () {
    final d = decodeText(Uint8List(0));
    expect(d.text, '');
    expect(d.encoding, TextEncoding.utf8);
  });

  test('async decode of a big file goes through compute and matches', () async {
    final big = List.filled(40000, 'line of text é\n').join();
    final bytes = Uint8List.fromList(utf8.encode(big));
    expect(bytes.length, greaterThan(kTextDecodeIsolateThreshold));
    final d = await decodeTextAsync(bytes);
    expect(d.text, big);
  });
}
