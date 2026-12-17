/// Markdown formatting as pure text transforms: (text, selection) in, a
/// minimal [MdEdit] out. Pure so every rule is unit-tested without a widget;
/// the toolbar applies the edit through the editor's own `replaceSelection`,
/// which keeps undo history (assigning the whole text would wipe it).
class MdEdit {
  const MdEdit({
    required this.replaceStart,
    required this.replaceEnd,
    required this.replacement,
    required this.selStart,
    required this.selEnd,
  });

  /// The span of the ORIGINAL text that [replacement] takes the place of.
  final int replaceStart;
  final int replaceEnd;
  final String replacement;

  /// Where the selection should sit in the text AFTER the edit.
  final int selStart;
  final int selEnd;

  String applyTo(String text) =>
      text.replaceRange(replaceStart, replaceEnd, replacement);

  @override
  String toString() =>
      'MdEdit([$replaceStart,$replaceEnd) -> "$replacement", sel $selStart-$selEnd)';
}

int _lineStart(String t, int i) => i <= 0 ? 0 : t.lastIndexOf('\n', i - 1) + 1;

int _lineEnd(String t, int i) {
  final n = t.indexOf('\n', i);
  return n < 0 ? t.length : n;
}

/// **bold**, *italic*, ~~strike~~: wraps the selection in [open]/[close]; on
/// an already wrapped selection (markers just outside it, or inside it) it
/// takes them off instead. With nothing selected it drops a pair and parks
/// the caret between them.
MdEdit mdWrapInline(String text, int start, int end, String open,
    [String? close]) {
  close ??= open;
  final ol = open.length, cl = close.length;
  // Markers just outside the selection.
  if (start >= ol &&
      end + cl <= text.length &&
      text.substring(start - ol, start) == open &&
      text.substring(end, end + cl) == close &&
      !_isLongerRun(text, start - ol, open, before: true) &&
      !_isLongerRun(text, end + cl - 1, close, before: false)) {
    return MdEdit(
      replaceStart: start - ol,
      replaceEnd: end + cl,
      replacement: text.substring(start, end),
      selStart: start - ol,
      selEnd: end - ol,
    );
  }
  // Markers inside the selection.
  final sel = text.substring(start, end);
  if (sel.length >= ol + cl && sel.startsWith(open) && sel.endsWith(close)) {
    final inner = sel.substring(ol, sel.length - cl);
    return MdEdit(
      replaceStart: start,
      replaceEnd: end,
      replacement: inner,
      selStart: start,
      selEnd: start + inner.length,
    );
  }
  if (start == end) {
    return MdEdit(
      replaceStart: start,
      replaceEnd: end,
      replacement: '$open$close',
      selStart: start + ol,
      selEnd: start + ol,
    );
  }
  return MdEdit(
    replaceStart: start,
    replaceEnd: end,
    replacement: '$open$sel$close',
    selStart: start + ol,
    selEnd: end + ol,
  );
}

/// `*` vs `**`: italic markers sitting inside a bold pair must not be
/// mistaken for "already italic". True when the marker at [at] is part of a
/// longer run of the same character.
bool _isLongerRun(String t, int at, String marker, {required bool before}) {
  if (marker.length != 1) return false;
  final c = marker;
  if (before) {
    return at > 0 && t[at - 1] == c;
  }
  return at + 1 < t.length && t[at + 1] == c;
}

/// Cycles the heading level of the line holding [start]: plain, #, ##, ###,
/// plain. (Deeper levels exist but are reached by typing; three is what
/// people toggle between.)
MdEdit mdCycleHeading(String text, int start, int end) {
  final ls = _lineStart(text, start);
  final le = _lineEnd(text, ls);
  final line = text.substring(ls, le);
  final m = RegExp(r'^(#{1,6})[ \t]+').firstMatch(line);
  final level = m == null ? 0 : m.group(1)!.length;
  final next = level >= 3 ? 0 : level + 1;
  final prefixLen = m?.end ?? 0;
  final newPrefix = next == 0 ? '' : '${'#' * next} ';
  final delta = newPrefix.length - prefixLen;
  return MdEdit(
    replaceStart: ls,
    replaceEnd: ls + prefixLen,
    replacement: newPrefix,
    selStart: (start + delta).clamp(ls, text.length + delta),
    selEnd: (end + delta).clamp(ls, text.length + delta),
  );
}

enum MdListKind { bullet, numbered, task, quote }

final _anyPrefix =
    RegExp(r'^(\s*)(?:[-*+] \[[ xX]\] |[-*+] |\d+[.)] |> ?)');

String _prefixFor(MdListKind k, int i) {
  switch (k) {
    case MdListKind.bullet:
      return '- ';
    case MdListKind.numbered:
      return '${i + 1}. ';
    case MdListKind.task:
      return '- [ ] ';
    case MdListKind.quote:
      return '> ';
  }
}

bool _hasKind(String line, MdListKind k) {
  switch (k) {
    case MdListKind.bullet:
      return RegExp(r'^\s*[-*+] (?!\[[ xX]\] )').hasMatch(line);
    case MdListKind.numbered:
      return RegExp(r'^\s*\d+[.)] ').hasMatch(line);
    case MdListKind.task:
      return RegExp(r'^\s*[-*+] \[[ xX]\] ').hasMatch(line);
    case MdListKind.quote:
      return RegExp(r'^\s*> ?').hasMatch(line);
  }
}

/// Bullet / numbered / task / quote over every line the selection touches.
/// If they ALL already carry that marker it is removed; otherwise it is set
/// (replacing a different list marker, so bullet to numbered converts
/// rather than stacking). Blank lines are left alone.
MdEdit mdToggleLines(String text, int start, int end, MdListKind kind) {
  final ls = _lineStart(text, start);
  // A selection that ends exactly at a line start does not touch that line.
  final lastChar = (end > start && end > 0 && text[end - 1] == '\n') ? end - 1 : end;
  final le = _lineEnd(text, lastChar);
  final lines = text.substring(ls, le).split('\n');
  final content = lines.where((l) => l.trim().isNotEmpty).toList();
  final remove = content.isNotEmpty && content.every((l) => _hasKind(l, kind));
  var n = 0;
  final out = <String>[];
  for (final line in lines) {
    if (line.trim().isEmpty) {
      out.add(line);
      continue;
    }
    final m = _anyPrefix.firstMatch(line);
    final indent = m?.group(1) ?? RegExp(r'^\s*').firstMatch(line)!.group(0)!;
    final body = m == null ? line.substring(indent.length) : line.substring(m.end);
    out.add(remove ? '$indent$body' : '$indent${_prefixFor(kind, n)}$body');
    n++;
  }
  final joined = out.join('\n');
  // Keep the caret where it was relative to its line when nothing selected;
  // select the whole changed block otherwise.
  if (start == end) {
    final delta = joined.length - (le - ls);
    final p = (start + delta).clamp(ls, ls + joined.length);
    return MdEdit(
        replaceStart: ls, replaceEnd: le, replacement: joined, selStart: p, selEnd: p);
  }
  return MdEdit(
      replaceStart: ls,
      replaceEnd: le,
      replacement: joined,
      selStart: ls,
      selEnd: ls + joined.length);
}

/// `[selection](url)` with `url` selected for typing over. A selected URL
/// becomes `[link](that-url)` with `link` selected. Nothing selected inserts
/// `[text](url)` with `text` selected.
MdEdit mdInsertLink(String text, int start, int end) {
  final sel = text.substring(start, end);
  if (RegExp(r'^https?://\S+$').hasMatch(sel)) {
    const label = 'link';
    return MdEdit(
      replaceStart: start,
      replaceEnd: end,
      replacement: '[$label]($sel)',
      selStart: start + 1,
      selEnd: start + 1 + label.length,
    );
  }
  if (sel.isEmpty) {
    const t = 'text', u = 'url';
    return MdEdit(
      replaceStart: start,
      replaceEnd: end,
      replacement: '[$t]($u)',
      selStart: start + 1,
      selEnd: start + 1 + t.length,
    );
  }
  final urlAt = start + sel.length + 3;
  return MdEdit(
    replaceStart: start,
    replaceEnd: end,
    replacement: '[$sel](url)',
    selStart: urlAt,
    selEnd: urlAt + 3,
  );
}

/// Inline `code` for a one-line selection (toggling), a fenced block for a
/// multi-line one.
MdEdit mdCode(String text, int start, int end) {
  final sel = text.substring(start, end);
  if (sel.contains('\n')) {
    final fenced = sel.startsWith('```') && sel.trimRight().endsWith('```');
    if (fenced) {
      var inner = sel.trim();
      inner = inner.substring(3, inner.length - 3);
      final nl = inner.indexOf('\n');
      inner = nl < 0 ? inner : inner.substring(nl + 1);
      inner = inner.endsWith('\n') ? inner.substring(0, inner.length - 1) : inner;
      return MdEdit(
          replaceStart: start,
          replaceEnd: end,
          replacement: inner,
          selStart: start,
          selEnd: start + inner.length);
    }
    final block = '```\n$sel${sel.endsWith('\n') ? '' : '\n'}```';
    return MdEdit(
        replaceStart: start,
        replaceEnd: end,
        replacement: block,
        selStart: start + 4,
        selEnd: start + 4 + sel.length);
  }
  return mdWrapInline(text, start, end, '`');
}

/// One heading of a document, for the Contents sheet.
class MdHeading {
  const MdHeading(this.level, this.title, this.line);
  final int level;
  final String title;

  /// 0-based line in the source.
  final int line;
}

/// ATX headings (`# Title`) and setext (`Title\n====`), outside fenced code.
List<MdHeading> mdHeadings(String text) {
  final out = <MdHeading>[];
  final lines = text.split('\n');
  String? fence;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    final f = RegExp(r'^\s{0,3}(```+|~~~+)').firstMatch(l);
    if (f != null) {
      final marker = f.group(1)!;
      if (fence == null) {
        fence = marker[0];
      } else if (marker[0] == fence) {
        fence = null;
      }
      continue;
    }
    if (fence != null) continue;
    final m = RegExp(r'^\s{0,3}(#{1,6})[ \t]+(.*?)(?:[ \t]+#+)?[ \t]*$').firstMatch(l);
    if (m != null) {
      final title = _stripInline(m.group(2)!);
      if (title.isNotEmpty) out.add(MdHeading(m.group(1)!.length, title, i));
      continue;
    }
    if (i + 1 < lines.length &&
        l.trim().isNotEmpty &&
        !l.startsWith(RegExp(r'\s*([-*+>|]|\d+[.)])\s')) &&
        RegExp(r'^\s{0,3}(=+|-{2,})\s*$').hasMatch(lines[i + 1])) {
      out.add(MdHeading(lines[i + 1].trimLeft().startsWith('=') ? 1 : 2,
          _stripInline(l.trim()), i));
    }
  }
  return out;
}

String _stripInline(String s) => s
    .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!)
    .replaceAll(RegExp(r'[*_`~]'), '')
    .trim();
