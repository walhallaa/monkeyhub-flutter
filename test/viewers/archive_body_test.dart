import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/archive/archive_body.dart';
import 'package:monkeyhub/viewers/archive/archive_model.dart';
import 'package:monkeyhub/viewers/viewer_controller.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:monkeyhub/viewers/viewer_source.dart';

import 'body_render_helper.dart';

Uint8List sampleZip() {
  final a = Archive()
    ..add(ArchiveFile.string('README.md', '# Hello\n'))
    ..add(ArchiveFile.string('src/main.dart', 'void main() {}\n'))
    ..add(ArchiveFile.string('src/util/strings.dart', '// strings\n' * 100))
    ..add(ArchiveFile.string('docs/guide.pdf', 'pdf'))
    ..add(ArchiveFile.string('data/people.csv', 'a,b\n1,2\n'))
    ..add(ArchiveFile.string('__MACOSX/._README.md', 'junk'))
    ..add(ArchiveFile.string('src/.DS_Store', 'junk'));
  return Uint8List.fromList(ZipEncoder().encode(a));
}

Uint8List sampleTarGz() {
  final a = Archive()
    ..add(ArchiveFile.string('pkg/a.txt', 'alpha'))
    ..add(ArchiveFile.string('pkg/sub/b.json', '{"b":1}'));
  return Uint8List.fromList(GZipEncoder().encode(TarEncoder().encode(a)));
}

ViewerBodyContext ctxFor(Uint8List bytes, String name, ViewerController c) => ViewerBodyContext(
      bytes: bytes,
      source: ViewerSource.memory(bytes, fileName: name),
      kind: ViewerKind.archive,
      controller: c,
    );

void main() {
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(390, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  test('zip listing hides junk and keeps folders implicit', () {
    final l = listArchive((bytes: sampleZip(), fileName: 'p.zip'));
    final paths = l.entries.map((e) => e.path).toSet();
    expect(paths, containsAll(['README.md', 'src/main.dart', 'src/util/strings.dart']));
    expect(paths.any((p) => p.contains('__MACOSX') || p.endsWith('.DS_Store')), isFalse);
    final tree = buildArchiveTree(l.entries);
    expect(tree.dirs.keys.toSet(), {'src', 'docs', 'data'});
    expect(tree.dirAt(['src'])!.dirs.keys, ['util']);
  });

  test('extract zip entry round trips', () {
    final r = extractEntry((bytes: sampleZip(), fileName: 'p.zip', entryPath: 'src/main.dart'));
    expect(utf8.decode(r.bytes!), 'void main() {}\n');
    final miss = extractEntry((bytes: sampleZip(), fileName: 'p.zip', entryPath: 'nope'));
    expect(miss.error, ArchiveExtractError.failed);
  });

  test('tar.gz lists and extracts', () {
    final bytes = sampleTarGz();
    final l = listArchive((bytes: bytes, fileName: 'x.tar.gz'));
    expect(l.entries.where((e) => !e.isDir).map((e) => e.path).toSet(),
        {'pkg/a.txt', 'pkg/sub/b.json'});
    final r = extractEntry((bytes: bytes, fileName: 'x.tar.gz', entryPath: 'pkg/a.txt'));
    expect(utf8.decode(r.bytes!), 'alpha');
  });

  test('single .gz is one entry named without the extension', () {
    final gz = Uint8List.fromList(GZipEncoder().encode(utf8.encode('hello world')));
    final l = listArchive((bytes: gz, fileName: 'notes.txt.gz'));
    expect(l.entries.single.path, 'notes.txt');
    expect(l.entries.single.size, 11);
    final r = extractEntry((bytes: gz, fileName: 'notes.txt.gz', entryPath: 'notes.txt'));
    expect(utf8.decode(r.bytes!), 'hello world');
  });

  test('zip bomb guard refuses > 100x for > 10 MB', () {
    final big = Uint8List(12 * 1024 * 1024);
    final gz = Uint8List.fromList(GZipEncoder().encode(big));
    expect(gz.length * 100 < big.length, isTrue);
    final r = extractEntry((bytes: gz, fileName: 'zeros.bin.gz', entryPath: 'zeros.bin'));
    expect(r.error, ArchiveExtractError.bomb);
  });

  test('garbage is a failed listing', () {
    final l = listArchive((bytes: Uint8List.fromList(List.filled(600, 7)), fileName: 'x.zip'));
    expect(l.failed, isTrue);
  });

  testWidgets('lists folders first, navigates, filters, opens nested', (t) async {
    phone(t);
    for (final light in [false, true]) {
      await t.pumpWidget(const SizedBox());
      ViewerSource? opened;
      final c = ViewerController(openNested: (s) => opened = s);
      final bytes = sampleZip();
      await t.pumpWidget(themedHost(ArchiveBody(ctx: ctxFor(bytes, 'project.zip', c)), light: light));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('src'), findsOneWidget);
      expect(find.text('README.md'), findsOneWidget);
      expect(c.status, startsWith('5 files'));
      if (!light) {
        await t.tap(find.text('src'));
        await t.pump();
        expect(find.text('main.dart'), findsOneWidget);
        await savePng(t, 'archive_folder_dark');
        c.find!.search('strings');
        await t.pump();
        expect(find.text('strings.dart'), findsOneWidget);
        expect(find.text('main.dart'), findsNothing);
        c.find!.clear();
        await t.pump();
        await t.tap(find.text('main.dart'));
        await t.pump();
        for (var i = 0; i < 20 && opened == null; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await t.pump();
        }
        expect(opened?.fileName, 'main.dart');
      } else {
        await savePng(t, 'archive_root_light');
      }
    }
  });
}
