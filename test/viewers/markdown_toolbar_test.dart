import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/viewers/text/markdown_toolbar.dart';

/// Applies the edit and returns text with the resulting selection marked
/// `|` (caret) or `[...]` (range), so each rule reads as one line.
String run(String text, int s, int e, MdEdit Function(String, int, int) f) {
  final edit = f(text, s, e);
  final out = edit.applyTo(text);
  if (edit.selStart == edit.selEnd) {
    return out.replaceRange(edit.selStart, edit.selEnd, '|');
  }
  return out
      .replaceRange(edit.selEnd, edit.selEnd, ']')
      .replaceRange(edit.selStart, edit.selStart, '[');
}

void main() {
  group('wrap inline', () {
    MdEdit bold(String t, int s, int e) => mdWrapInline(t, s, e, '**');
    MdEdit ital(String t, int s, int e) => mdWrapInline(t, s, e, '*');

    test('wraps a selection and keeps it selected', () {
      expect(run('say hello now', 4, 9, bold), 'say **[hello]** now');
    });
    test('caret inserts a pair', () {
      expect(run('ab', 1, 1, bold), 'a**|**b');
    });
    test('unwraps markers outside the selection', () {
      expect(run('say **hello** now', 6, 11, bold), 'say [hello] now');
    });
    test('unwraps markers inside the selection', () {
      expect(run('say **hello** now', 4, 13, bold), 'say [hello] now');
    });
    test('italic inside bold is not mistaken for already italic', () {
      expect(run('**hi**', 2, 4, ital), '***[hi]***');
    });
  });

  group('heading', () {
    test('cycles none, 1, 2, 3, none', () {
      var t = 'Title';
      for (final want in ['# Title', '## Title', '### Title', 'Title']) {
        t = mdCycleHeading(t, 2, 2).applyTo(t);
        expect(t, want);
      }
    });
    test('only touches the caret line', () {
      expect(mdCycleHeading('a\nb\nc', 2, 2).applyTo('a\nb\nc'), 'a\n# b\nc');
    });
    test('deeper levels reset to plain', () {
      expect(mdCycleHeading('#### x', 0, 0).applyTo('#### x'), 'x');
    });
  });

  group('line prefixes', () {
    MdEdit bullet(String t, int s, int e) => mdToggleLines(t, s, e, MdListKind.bullet);
    MdEdit num(String t, int s, int e) => mdToggleLines(t, s, e, MdListKind.numbered);
    MdEdit task(String t, int s, int e) => mdToggleLines(t, s, e, MdListKind.task);
    MdEdit quote(String t, int s, int e) => mdToggleLines(t, s, e, MdListKind.quote);

    test('bullets every selected line, then removes them', () {
      const t = 'a\nb\nc';
      final on = mdToggleLines(t, 0, 3, MdListKind.bullet).applyTo(t);
      expect(on, '- a\n- b\nc');
      final off = mdToggleLines(on, 0, on.indexOf('c') - 1, MdListKind.bullet).applyTo(on);
      expect(off, t);
    });
    test('numbering counts up and skips blank lines', () {
      expect(num('a\n\nb', 0, 4).applyTo('a\n\nb'), '1. a\n\n2. b');
    });
    test('bullet converts to numbered instead of stacking', () {
      expect(num('- a\n- b', 0, 7).applyTo('- a\n- b'), '1. a\n2. b');
    });
    test('task and quote', () {
      expect(task('a', 0, 0).applyTo('a'), '- [ ] a');
      expect(quote('a', 0, 0).applyTo('a'), '> a');
    });
    test('selection ending at a line start excludes that line', () {
      expect(bullet('a\nb', 0, 2).applyTo('a\nb'), '- a\nb');
    });
    test('keeps indentation', () {
      expect(bullet('  a', 2, 2).applyTo('  a'), '  - a');
    });
    test('caret stays on its text', () {
      expect(run('abc', 2, 2, bullet), '- ab|c');
    });
  });

  group('link and code', () {
    test('selection becomes the label, url selected', () {
      expect(run('see docs now', 4, 8, mdInsertLink), 'see [docs]([url]) now');
    });
    test('selected URL becomes the target', () {
      expect(run('https://a.b/c', 0, 13, mdInsertLink), '[[link]](https://a.b/c)');
    });
    test('empty selection inserts a template', () {
      expect(run('x', 1, 1, mdInsertLink), 'x[[text]](url)');
    });
    test('inline code toggles', () {
      final on = mdCode('call f now', 5, 6).applyTo('call f now');
      expect(on, 'call `f` now');
      expect(mdCode(on, 6, 7).applyTo(on), 'call f now');
    });
    test('multi-line selection becomes a fence and back', () {
      const t = 'a\nb';
      final on = mdCode(t, 0, 3).applyTo(t);
      expect(on, '```\na\nb\n```');
      expect(mdCode(on, 0, on.length).applyTo(on), 'a\nb');
    });
  });

  group('headings list', () {
    test('ATX, setext, and nothing from fenced code', () {
      const t = '# One\ntext\n## Two ##\n```\n# not\n```\nThree\n=====\n#hashtag\n';
      final h = mdHeadings(t);
      expect(h.map((e) => '${e.level}:${e.title}').toList(), ['1:One', '2:Two', '1:Three']);
      expect(h.last.line, 6);
    });
    test('inline markup is stripped', () {
      expect(mdHeadings('## The `code` and [link](x)')[0].title, 'The code and link');
    });
  });
}
