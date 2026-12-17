import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/sheet/sheet_body.dart';
import 'package:monkeyhub/viewers/viewer_controller.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:monkeyhub/viewers/viewer_source.dart';

import 'body_render_helper.dart';

ViewerBodyContext ctxFor(String csv, ViewerController c, {String name = 'people.csv'}) {
  final bytes = Uint8List.fromList(utf8.encode(csv));
  return ViewerBodyContext(
    bytes: bytes,
    source: ViewerSource.memory(bytes, fileName: name),
    kind: ViewerKind.sheet,
    controller: c,
  );
}

const sample = 'Name,City,Age,Score,Notes\n'
    'Augusta Ada King-Noel Countess of Lovelace and daughter of Lord Byron,London,36,98.5,"Wrote the first program, famously, in 1843 for the Analytical Engine"\n'
    'Grace Hopper,New York,85,99,Compiler pioneer\n'
    'Alan Turing,Wilmslow,41,97.25,Breaker of codes\n'
    'Katherine Johnson,White Sulphur Springs,101,100,Orbital mechanics\n'
    'Linus Torvalds,Portland,55,88,Kernel\n';

Future<void> pumpSheet(WidgetTester t, String csv, ViewerController c, {bool light = false}) async {
  await t.pumpWidget(themedHost(SheetBody(ctx: ctxFor(csv, c)), light: light));
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

void main() {
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(390, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('renders header, status, selection and detail strip (dark + light)', (t) async {
    phone(t);
    for (final light in [false, true]) {
      await t.pumpWidget(const SizedBox());
      final c = ViewerController(openNested: (_) {});
      await pumpSheet(t, sample, c, light: light);
      expect(find.textContaining('Augusta Ada'), findsOneWidget);
      expect(find.text('Name'), findsOneWidget);
      expect(c.status, '5 rows · 5 columns');
      await t.tap(find.textContaining('Augusta Ada'));
      await t.pump();
      await savePng(t, light ? 'sheet_light' : 'sheet_dark');
    }
  });

  testWidgets('editing commits, marks dirty and exports', (t) async {
    phone(t);
    final c = ViewerController(openNested: (_) {});
    await pumpSheet(t, sample, c);
    expect(c.editable, isTrue);
    c.editing = true;
    await t.pump();
    await t.tap(find.text('Grace Hopper'));
    await t.pump();
    await t.tap(find.text('Grace Hopper'));
    await t.pump();
    await t.pump();
    await t.enterText(find.byType(EditableText), 'Grace B. Hopper');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pump();
    expect(c.dirty, isTrue);
    final out = utf8.decode((await t.runAsync(() => c.exportEdited!()))!);
    expect(out, contains('Grace B. Hopper,New York'));
    await savePng(t, 'sheet_editing');
  });

  testWidgets('find highlights and reports counts', (t) async {
    phone(t);
    final c = ViewerController(openNested: (_) {});
    await pumpSheet(t, sample, c);
    c.find!.search('LON');
    await t.pump(const Duration(milliseconds: 20));
    await t.pump(const Duration(milliseconds: 20));
    expect(c.find!.status.value.total, 1);
    c.find!.clear();
    await t.pump();
  });

  testWidgets('100k rows x 10 columns builds and scrolls', (t) async {
    phone(t);
    final b = StringBuffer('id,name,a,b,c,d,e,f,g,h\n');
    for (var i = 0; i < 100000; i++) {
      b.write('$i,name $i,${i * 2},x,y,z,1.5,w,v,u\n');
    }
    final c = ViewerController(openNested: (_) {});
    final bytes = Uint8List.fromList(utf8.encode(b.toString()));
    await t.pumpWidget(themedHost(SheetBody(
        ctx: ViewerBodyContext(
            bytes: bytes,
            source: ViewerSource.memory(bytes, fileName: 'big.csv'),
            kind: ViewerKind.sheet,
            controller: c))));
    for (var i = 0; i < 30 && c.status == null; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump();
    }
    expect(c.status, '100,000 rows · 10 columns');
    final sw = Stopwatch()..start();
    await t.drag(find.byType(SheetBody), const Offset(0, -3000));
    await t.pump();
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });
}
