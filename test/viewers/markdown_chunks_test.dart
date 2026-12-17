import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/text/markdown_chunks.dart';

void main() {
  test('every heading starts a chunk; fenced # lines do not', () {
    const t = '# A\ntext\n\n## B\n```\n# not\n```\nmore\n\n# C';
    final c = splitMarkdown(t);
    expect(c.map((e) => e.startLine).toList(), [0, 3, 9]);
    expect(c[1].source, contains('# not'));
  });

  test('reference definitions travel with every chunk', () {
    const t = '# A\n[x][r]\n\n# B\n[y][r]\n\n[r]: https://e.com';
    final c = splitMarkdown(t);
    expect(c, hasLength(2));
    for (final ch in c) {
      expect(ch.source, contains('[r]: https://e.com'));
    }
  });

  test('long section is cut at a plain paragraph, never inside a list', () {
    final b = StringBuffer('# H\n');
    for (var i = 0; i < 40; i++) {
      b.write('1. item $i\n\n   more text of the item to add size here\n\n');
    }
    b.write('Plain paragraph after list.\n');
    final c = splitMarkdown(b.toString(), target: 300);
    // The only safe cut is before the plain paragraph.
    expect(c, hasLength(2));
    expect(c[1].source.trimLeft(), startsWith('Plain paragraph'));
  });

  test('chunkIndexForLine', () {
    final c = splitMarkdown('# A\nx\n# B\ny\n# C');
    expect(chunkIndexForLine(c, 0), 0);
    expect(chunkIndexForLine(c, 1), 0);
    expect(chunkIndexForLine(c, 3), 1);
    expect(chunkIndexForLine(c, 4), 2);
  });

  test('slug', () {
    expect(mdSlug('Hello, World! Café'), 'hello-world-café');
  });

  test('empty text yields one empty chunk', () {
    expect(splitMarkdown(''), hasLength(1));
  });
}
