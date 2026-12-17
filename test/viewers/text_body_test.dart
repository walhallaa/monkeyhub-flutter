import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/viewers/text/text_body.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:re_editor/re_editor.dart';

import 'text_viewer_host.dart';

const _dart = r'''
import 'dart:async';

/// A tiny example to look at.
class Counter extends ChangeNotifier {
  int _value = 0;
  final String label;

  Counter(this.label);

  int get value => _value;

  Future<void> increment({int by = 1}) async {
    if (by <= 0) throw ArgumentError('by must be positive: $by');
    _value += by;
    notifyListeners(); // tell the world
    print("now at ${_value}");
  }
}

void main() {
  final c = Counter('clicks');
  for (var i = 0; i < 3; i++) {
    c.increment(by: i + 1);
  }
}
''';

void main() {
  setUpAll(loadShotFonts);

  Future<void> pumpBody(WidgetTester tester, Uint8List bytes, String name,
      ViewerKind kind, {required dynamic controller, GlobalKey? key, dynamic theme}) async {
    await tester.pumpWidget(viewerHost(
      TextBody(ctx: viewerCtx(bytes, name, kind, controller)),
      boundary: key,
      theme: theme,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('code file: status, find, edit and export round trip', (tester) async {
    final ctl = newController();
    final bytes = Uint8List.fromList(utf8.encode(_dart.replaceAll('\n', '\r\n')));
    await pumpBody(tester, bytes, 'counter.dart', ViewerKind.code, controller: ctl);
    await settle(tester);

    expect(ctl.editable, isTrue);
    expect(ctl.find, isNotNull);
    expect(ctl.status, contains('UTF-8'));
    expect(ctl.status, contains('CRLF'));
    expect(ctl.actions, hasLength(1));

    // Export without edits is byte identical (CRLF restored).
    expect(await ctl.exportEdited!(), bytes);
    expect(ctl.dirty, isFalse);

    ctl.editing = true;
    await tester.pump();
    final editor = tester.widget<CodeEditor>(find.byType(CodeEditor));
    expect(editor.readOnly, isFalse);
    editor.controller!.replaceSelection('// hi\n');
    await tester.pump();
    expect(ctl.dirty, isTrue);
    final out = utf8.decode(await ctl.exportEdited!());
    expect(out.startsWith('// hi\r\nimport'), isTrue);

    // Back to the original text: not dirty any more.
    editor.controller!.undo();
    await tester.pump(const Duration(milliseconds: 400));
    expect(ctl.dirty, isFalse);
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('find counts matches', (tester) async {
    final ctl = newController();
    await pumpBody(tester, Uint8List.fromList(utf8.encode(_dart)), 'a.dart',
        ViewerKind.code, controller: ctl);
    ctl.find!.search('increment');
    await settle(tester, ms: 400);
    expect(ctl.find!.status.value.total, 2);
    expect(ctl.find!.status.value.current, greaterThan(0));
    ctl.find!.next();
    await tester.pump();
    ctl.find!.clear();
    await tester.pump();
    expect(ctl.find!.status.value.total, 0);
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('5 MB file builds fast', (tester) async {
    final ctl = newController();
    final line = 'final value_%d = compute(${'x' * 40}); // comment\n';
    final big = StringBuffer();
    var i = 0;
    while (big.length < 5 * 1024 * 1024) {
      big.write(line.replaceFirst('%d', '${i++}'));
    }
    final bytes = Uint8List.fromList(utf8.encode(big.toString()));
    final sw = Stopwatch()..start();
    await tester.pumpWidget(viewerHost(
      TextBody(ctx: viewerCtx(bytes, 'big.dart', ViewerKind.code, ctl)),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    sw.stop();
    // ignore: avoid_print
    print('5MB first render incl. isolate decode: ${sw.elapsedMilliseconds} ms');
    expect(find.byType(CodeEditor), findsOneWidget);
    expect(ctl.status, contains('lines'));
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  for (final dark in [true, false]) {
    testWidgets('PNG code ${dark ? 'dark' : 'light'}', (tester) async {
      tester.view.physicalSize = const Size(780, 1520);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final ctl = newController();
      await pumpBody(tester, Uint8List.fromList(utf8.encode(_dart)), 'counter.dart',
          ViewerKind.code,
          controller: ctl,
          key: key,
          theme: dark ? BasicTheme.midnight() : BasicTheme.daylight());
      await settle(tester);
      await writeShot(tester, key, 'text_code_${dark ? 'dark' : 'light'}');
      ctl.dispose();
      await tester.pumpWidget(const SizedBox());
    });
  }
}
