import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';

void main() {
  ViewerKind k(String name, [String? mime]) =>
      viewerKindFor(fileName: name, mimeType: mime);

  test('names place the common formats', () {
    expect(k('Report.PDF'), ViewerKind.pdf);
    expect(k('README.md'), ViewerKind.markdown);
    expect(k('data.csv'), ViewerKind.sheet);
    expect(k('export.tsv'), ViewerKind.sheet);
    expect(k('package.json'), ViewerKind.json);
    expect(k('photos.zip'), ViewerKind.archive);
    expect(k('backup.tar.gz'), ViewerKind.archive);
    expect(k('main.dart'), ViewerKind.code);
    expect(k('Dockerfile'), ViewerKind.code);
    expect(k('crash.log'), ViewerKind.text);
    expect(k('cat.png'), ViewerKind.image);
    expect(k('Thesis.docx'), ViewerKind.external);
    expect(k('book.epub'), ViewerKind.external);
  });

  test('a declared type places an extensionless name', () {
    expect(k('blob', 'application/pdf'), ViewerKind.pdf);
    expect(k('blob', 'text/plain'), ViewerKind.text);
    expect(k('blob', 'text/x-whatever'), ViewerKind.text);
    expect(k('blob', 'image/png'), ViewerKind.image);
    expect(k('blob'), ViewerKind.external);
  });

  test('code languages come from the name', () {
    expect(codeLanguageFor('a.ts'), 'typescript');
    expect(codeLanguageFor('Makefile'), 'makefile');
    expect(codeLanguageFor('x.zig'), isNull);
  });

  group('sniff', () {
    Uint8List b(List<int> v) => Uint8List.fromList(v);

    test('a %PDF header wins over the name', () {
      expect(sniff(ViewerKind.text, b(utf8.encode('%PDF-1.7 ...')), fileName: 'a.txt'),
          ViewerKind.pdf);
    });

    test('an extensionless zip becomes an archive, an Office zip does not', () {
      final zip = b([0x50, 0x4B, 0x03, 0x04, 0, 0]);
      expect(sniff(ViewerKind.external, zip, fileName: 'download'),
          ViewerKind.archive);
      expect(sniff(ViewerKind.external, zip, fileName: 'Thesis.docx'),
          ViewerKind.external);
      expect(sniff(ViewerKind.external, zip, fileName: 'book.epub'),
          ViewerKind.external);
    });

    test('an unplaced text file opens as text', () {
      expect(sniff(ViewerKind.external, b(utf8.encode('hello\nworld\n')), fileName: 'LICENSE'),
          ViewerKind.text);
      expect(sniff(ViewerKind.external, b(utf8.encode('Grüße, 日本語\n')), fileName: 'notes'),
          ViewerKind.text);
    });

    test('binary stays external', () {
      expect(sniff(ViewerKind.external, b([1, 2, 0, 0, 7, 255, 0, 3]), fileName: 'x.bin'),
          ViewerKind.external);
    });
  });

  test('looksLikeText tolerates a multi-byte character cut by the 8 KB head',
      () {
    final text = utf8.encode('é' * 5000); // 10 000 bytes, cut mid-char at 8192
    expect(looksLikeText(Uint8List.fromList(text)), isTrue);
  });

  test('looksLikeText accepts UTF-16 with a BOM and Windows-1252', () {
    expect(looksLikeText(Uint8List.fromList([0xFF, 0xFE, 0x68, 0, 0x69, 0])),
        isTrue);
    // "café résumé" in Windows-1252.
    expect(
        looksLikeText(Uint8List.fromList(
            [0x63, 0x61, 0x66, 0xE9, 0x20, 0x72, 0xE9, 0x73, 0x75, 0x6D, 0xE9])),
        isTrue);
  });
}
