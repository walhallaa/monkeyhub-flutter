import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/pdf/pdf_outline.dart';
import 'package:pdfrx/pdfrx.dart';

PdfOutlineNode node(String t, [List<PdfOutlineNode> kids = const []]) =>
    PdfOutlineNode(title: t, dest: PdfDest(1, PdfDestCommand.fit, null), children: kids);

void main() {
  group('flattenOutline', () {
    final tree = [
      node('A', [node('A1', [node('A1a')]), node('A2')]),
      node('B'),
    ];

    test('collapsed shows only the top level', () {
      final rows = flattenOutline(tree, {});
      expect(rows.map((r) => r.node.title), ['A', 'B']);
      expect(rows.first.hasChildren, isTrue);
      expect(rows.last.hasChildren, isFalse);
    });

    test('expanding a node reveals its children one level down', () {
      final rows = flattenOutline(tree, {'0'});
      expect(rows.map((r) => r.node.title), ['A', 'A1', 'A2', 'B']);
      expect(rows.map((r) => r.depth), [0, 1, 1, 0]);
      expect(rows.first.expanded, isTrue);
    });

    test('a nested open node needs its parent open too', () {
      expect(flattenOutline(tree, {'0.0'}).length, 2);
      final rows = flattenOutline(tree, {'0', '0.0'});
      expect(rows.map((r) => r.node.title), ['A', 'A1', 'A1a', 'A2', 'B']);
      expect(rows[2].path, '0.0.0');
    });
  });

  group('scrubFraction', () {
    test('centres the thumb on the finger and clamps', () {
      expect(scrubFraction(26, 500, 52), 0);
      expect(scrubFraction(-40, 500, 52), 0);
      expect(scrubFraction(500, 500, 52), 1);
      expect(scrubFraction(250, 500, 52), closeTo(0.5, 1e-9));
    });

    test('a track shorter than the thumb never divides by zero', () {
      expect(scrubFraction(10, 40, 52), 0);
    });
  });
}
