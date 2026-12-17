import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/json/json_body.dart';
import 'package:monkeyhub/viewers/json/json_model.dart';
import 'package:monkeyhub/viewers/viewer_controller.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:monkeyhub/viewers/viewer_source.dart';

import 'body_render_helper.dart';

Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));

ViewerBodyContext ctxFor(String json, ViewerController c, {String name = 'data.json'}) =>
    ViewerBodyContext(
      bytes: b(json),
      source: ViewerSource.memory(b(json), fileName: name),
      kind: ViewerKind.json,
      controller: c,
    );

const sample = '{"name":"MonkeyHub","version":2,"ok":true,"nothing":null,'
    '"tags":["chat","games","calls"],'
    '"owner":{"login":"murat","score":98.5,"profile":{"city":"Istanbul","langs":["tr","en"]}}}';

void main() {
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(390, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  test('parse ok, pretty, path and counts', () {
    final r = parseJsonBytes((bytes: b(sample), fileName: 'a.json'));
    expect(r.ok, isTrue);
    final root = JsonNode(r.value, null, null, 0);
    expect(root.count, 6);
    final langs = root.children[5].children[2].children[1];
    expect(langs.path, r'$.owner.profile.langs');
    expect(langs.children[1].path, r'$.owner.profile.langs[1]');
    expect(JsonNode({'a b': 1}, null, null, 0).children.first.path, r'$["a b"]');
  });

  test('invalid JSON reports line and column', () {
    final r = parseJsonBytes((bytes: b('{\n  "a": 1,\n  "b": oops\n}'), fileName: 'a.json'));
    expect(r.ok, isFalse);
    expect(r.line, 3);
    expect(r.column, greaterThan(5));
  });

  test('jsonc comments and trailing commas are tolerated', () {
    final r = parseJsonBytes((bytes: b('{\n // hi\n "a": [1,2,],\n "u": "http://x//y",\n}'), fileName: 'a.jsonc'));
    expect(r.ok, isTrue);
    expect((r.value as Map)['u'], 'http://x//y');
  });

  test('100k-node document parses and flattens fast', () {
    final items = List.generate(25000, (i) => {'id': i, 'n': 'item $i', 'ok': i.isEven});
    final bytes = b(jsonEncode({'items': items}));
    final sw = Stopwatch()..start();
    final r = parseJsonBytes((bytes: bytes, fileName: 'big.json'));
    final root = JsonNode(r.value, null, null, 0)..setExpandedDeep(true);
    final out = <JsonNode>[];
    root.flattenVisible(out);
    sw.stop();
    // ignore: avoid_print
    print('${out.length} nodes in ${sw.elapsedMilliseconds} ms');
    expect(out.length, greaterThan(100000));
    expect(sw.elapsedMilliseconds, lessThan(4000));
  });

  testWidgets('tree renders, counts, find, source toggle (dark + light)', (t) async {
    phone(t);
    for (final light in [false, true]) {
      await t.pumpWidget(const SizedBox());
      final c = ViewerController(openNested: (_) {});
      await t.pumpWidget(themedHost(JsonBody(ctx: ctxFor(sample, c)), light: light));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('{6}'), findsOneWidget);
      expect(find.textContaining('[3]'), findsOneWidget);
      if (!light) {
        c.find!.search('istanbul');
        await t.pump();
        await t.pump();
        expect(c.find!.status.value.total, 1);
      }
      await savePng(t, light ? 'json_tree_light' : 'json_tree_dark');
    }
  });

  testWidgets('invalid file falls back to source with the error', (t) async {
    phone(t);
    final c = ViewerController(openNested: (_) {});
    await t.pumpWidget(themedHost(JsonBody(ctx: ctxFor('{\n  "a": 1,\n  "b": oops\n}', c))));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('line 3'), findsOneWidget);
    await savePng(t, 'json_invalid');
  });
}
