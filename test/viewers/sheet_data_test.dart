import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/sheet/sheet_data.dart';

SheetData load(String text, {String name = 'a.csv'}) =>
    loadSheet((bytes: Uint8List.fromList(utf8.encode(text)), fileName: name));

void main() {
  test('sniffs comma, semicolon, tab and pipe', () {
    expect(sniffDelimiter('a,b,c\n1,2,3\n'), ',');
    expect(sniffDelimiter('a;b;c\n1;2;3\n'), ';');
    expect(sniffDelimiter('a\tb\tc\n1\t2\t3\n'), '\t');
    expect(sniffDelimiter('a|b|c\n1|2|3\n'), '|');
    expect(sniffDelimiter('a,b\n', fileName: 'x.tsv'), '\t');
    // Commas inside quotes do not count.
    expect(sniffDelimiter('"a,b";c\n"1,2";3\n'), ';');
  });

  test('parses quotes, embedded newlines and ragged rows', () {
    final d = load('name,note\r\n"Smith, J","say ""hi""\nnow"\r\nx\r\n');
    expect(d.rows[1], ['Smith, J', 'say "hi"\nnow']);
    expect(d.rows[2], ['x', '']);
    expect(d.columns, 2);
    expect(d.eol, '\r\n');
    expect(d.trailingNewline, isTrue);
  });

  test('BOM stripped, latin-1 fallback', () {
    final bom = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('a,b\n1,2')]);
    final d = loadSheet((bytes: bom, fileName: 'a.csv'));
    expect(d.rows[0][0], 'a');
    expect(d.bom, isTrue);
    final l1 = Uint8List.fromList([...latin1.encode('caf'), 0xE9, ...utf8.encode(',x\n')]);
    final d2 = loadSheet((bytes: l1, fileName: 'a.csv'));
    expect(d2.rows[0][0], 'café');
    expect(d2.latin1, isTrue);
  });

  test('header heuristic', () {
    expect(load('a,b\n1,2\n').looksLikeHeader, isTrue);
    expect(load('1,2\n3,4\n').looksLikeHeader, isFalse);
    expect(load('a,\n1,2\n').looksLikeHeader, isFalse);
    expect(load('a,b\n').looksLikeHeader, isFalse);
  });

  test('numeric columns', () {
    final d = load('n,t\n1,a\n2.5,b\n1,204,c\n'.replaceAll('1,204,c', '"1,204",c'));
    expect(d.numericColumns, [true, false]);
  });

  test('round trip keeps delimiter, eol, quoting', () {
    for (final src in [
      'a;b\r\n"x;y";"q""r"\r\n',
      'a\tb\n1\t"multi\nline"\n',
      'a,b\n1,2',
    ]) {
      final d = load(src, name: src.contains('\t') ? 'a.tsv' : 'a.csv');
      final out = utf8.decode(encodeSheet(d));
      expect(out, src);
    }
  });

  test('column letters', () {
    expect(columnLetters(0), 'A');
    expect(columnLetters(25), 'Z');
    expect(columnLetters(26), 'AA');
    expect(columnLetters(701), 'ZZ');
    expect(columnLetters(702), 'AAA');
  });

  test('100k x 10 parses fast', () {
    final b = StringBuffer('id,name,a,b,c,d,e,f,g,h\n');
    for (var i = 0; i < 100000; i++) {
      b.write('$i,"name $i",${i * 2},x,y,z,1.5,w,v,u\n');
    }
    final bytes = Uint8List.fromList(utf8.encode(b.toString()));
    final sw = Stopwatch()..start();
    final d = loadSheet((bytes: bytes, fileName: 'big.csv'));
    sw.stop();
    // ignore: avoid_print
    print('parsed ${d.rows.length} rows in ${sw.elapsedMilliseconds} ms');
    expect(d.rows.length, 100001);
    expect(sw.elapsedMilliseconds, lessThan(4000));
  });
}
