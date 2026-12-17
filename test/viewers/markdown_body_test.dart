import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/viewers/text/markdown_body.dart';
import 'package:monkeyhub/viewers/text/markdown_rendered.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:re_editor/re_editor.dart';

import 'text_viewer_host.dart';

const _doc = r'''
# Trip notes

A short document with **bold**, *italic*, ~~struck~~ text, `inline code` and a [link](https://example.com).

## Packing list

- [x] Passport
- [ ] Charger
- Socks
  - wool ones

1. First
2. Second

> Remember: the ferry leaves at **07:40**, not 08:40.

### Code

```dart
void main() {
  print('hello');
}
```

| City | Nights |
|------|-------:|
| Lisbon | 3 |
| Porto | 2 |

![map](map.png)

---

## Last words

Done[^1].

[^1]: A footnote.
''';

void main() {
  setUpAll(loadShotFonts);

  Future<void> pump(WidgetTester tester, String text, dynamic ctl,
      {GlobalKey? key, Size size = const Size(390, 760), dynamic theme}) async {
    final bytes = Uint8List.fromList(utf8.encode(text));
    await tester.pumpWidget(viewerHost(
      MarkdownBody(ctx: viewerCtx(bytes, 'notes.md', ViewerKind.markdown, ctl)),
      boundary: key,
      size: size,
      theme: theme,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('reading view, contents, edit, done, export', (tester) async {
    final ctl = newController();
    await pump(tester, _doc, ctl);
    await settle(tester, ms: 200);

    expect(ctl.editable, isTrue);
    expect(ctl.status, contains('UTF-8'));
    // 4 headings -> Contents is offered.
    expect(ctl.actions.map((a) => a.label), contains('Contents'));
    expect(find.byType(MarkdownRendered), findsOneWidget);
    expect(find.byType(CodeEditor), findsNothing);
    expect(await ctl.exportEdited!(), utf8.encode(_doc));

    ctl.editing = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CodeEditor), findsOneWidget);
    expect(ctl.actions, isEmpty);

    final code = tester.widget<CodeEditor>(find.byType(CodeEditor)).controller!;
    code.selection = const CodeLineSelection(
        baseIndex: 0, baseOffset: 2, extentIndex: 0, extentOffset: 7);
    await tester.pump();
    // Bold button wraps the selection.
    await tester.tap(find.bySemanticsLabel('Bold'));
    await tester.pump();
    expect(code.text.split('\n').first, '# **Trip **notes');
    expect(ctl.dirty, isTrue);

    ctl.editing = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CodeEditor), findsNothing);
    final r = tester.state<MarkdownRenderedState>(find.byType(MarkdownRendered));
    expect(r.headings.first.title, 'Trip notes');
    final out = utf8.decode(await ctl.exportEdited!());
    expect(out.startsWith('# **Trip **notes'), isTrue);
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rendered find counts and large doc is lazy', (tester) async {
    final ctl = newController();
    final big = StringBuffer();
    var i = 0;
    while (big.length < 400 * 1024) {
      big.write('## Section ${i++}\n\nSome paragraph with `code` and **bold** words, needle here.\n\n- one\n- two\n\n');
    }
    await pump(tester, big.toString(), ctl);
    await settle(tester, ms: 800);
    expect(find.byType(ListView), findsWidgets);
    ctl.find!.search('needle');
    await tester.pump();
    expect(ctl.find!.status.value.total, i);
    ctl.find!.next();
    await tester.pump(const Duration(milliseconds: 500));
    expect(ctl.find!.status.value.current, 2);
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('PNG reading light', (tester) async {
    tester.view.physicalSize = const Size(780, 1520);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final ctl = newController();
    await pump(tester, _doc, ctl, key: key, theme: BasicTheme.daylight());
    await settle(tester, ms: 300);
    await writeShot(tester, key, 'md_read_light');
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('PNG reading dark', (tester) async {
    tester.view.physicalSize = const Size(780, 1520);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final ctl = newController();
    await pump(tester, _doc, ctl, key: key);
    await settle(tester, ms: 300);
    await writeShot(tester, key, 'md_read_dark');
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('PNG edit phone', (tester) async {
    tester.view.physicalSize = const Size(780, 1520);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final ctl = newController();
    await pump(tester, _doc, ctl, key: key, theme: BasicTheme.daylight());
    await settle(tester, ms: 200);
    ctl.editing = true;
    await tester.pump();
    await settle(tester, ms: 500);
    await writeShot(tester, key, 'md_edit_phone');
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('PNG edit wide', (tester) async {
    tester.view.physicalSize = const Size(2400, 1400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final ctl = newController();
    await pump(tester, _doc, ctl, key: key, size: const Size(1200, 700));
    await settle(tester, ms: 200);
    ctl.editing = true;
    await tester.pump();
    await settle(tester, ms: 500);
    await writeShot(tester, key, 'md_edit_wide');
    ctl.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
