/// A top-level slice of a markdown document, rendered on its own.
///
/// Splitting is what makes a large document cheap: only the chunks near the
/// viewport are built (`ListView.builder`), and every heading starts a chunk,
/// so "scroll to heading" is "scroll to chunk".
class MdChunk {
  const MdChunk({required this.source, required this.startLine});

  /// Markdown source of this slice, with the document's link-reference
  /// definitions appended so `[text][ref]` still resolves.
  final String source;

  /// 0-based line of the original document this chunk starts on.
  final int startLine;
}

final _fence = RegExp(r'^\s{0,3}(```+|~~~+)');
final _atx = RegExp(r'^\s{0,3}#{1,6}(?:[ \t]|$)');
final _refDef = RegExp(r'^\s{0,3}\[[^\]^][^\]]*\]:\s*\S');

/// Longest a chunk grows before the next safe blank line ends it.
const int kMdChunkTarget = 6000;

/// Splits [text] into chunks.
///
/// A new chunk starts at every ATX heading and, inside a long section, at a
/// blank line followed by an unindented plain paragraph (never before a list
/// item, quote, table row or indented line: cutting there would restart
/// numbering or split one construct in two). Fenced code is never cut.
List<MdChunk> splitMarkdown(String text, {int target = kMdChunkTarget}) {
  final lines = text.split('\n');
  final refs = <String>[];
  final starts = <int>[0];

  String? fence;
  var size = 0;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    final f = _fence.firstMatch(l);
    if (f != null) {
      final c = f.group(1)![0];
      if (fence == null) {
        fence = c;
      } else if (fence == c) {
        fence = null;
      }
      size += l.length + 1;
      continue;
    }
    if (fence != null) {
      size += l.length + 1;
      continue;
    }
    if (_refDef.hasMatch(l)) refs.add(l.trim());
    final isHeading = _atx.hasMatch(l);
    final safeParagraph = size >= target &&
        i > 0 &&
        lines[i - 1].trim().isEmpty &&
        l.isNotEmpty &&
        RegExp(r'^[^\s\-*+>|#\d\[`~]').hasMatch(l);
    if (i > 0 && (isHeading || safeParagraph) && i != starts.last) {
      starts.add(i);
      size = 0;
    }
    size += l.length + 1;
  }

  final tail = refs.isEmpty ? '' : '\n\n${refs.join('\n')}\n';
  final out = <MdChunk>[];
  for (var k = 0; k < starts.length; k++) {
    final from = starts[k];
    final to = k + 1 < starts.length ? starts[k + 1] : lines.length;
    final body = lines.sublist(from, to).join('\n');
    if (body.trim().isEmpty && out.isNotEmpty) continue;
    out.add(MdChunk(source: '$body$tail', startLine: from));
  }
  if (out.isEmpty) out.add(const MdChunk(source: '', startLine: 0));
  return out;
}

/// Index of the chunk holding [line].
int chunkIndexForLine(List<MdChunk> chunks, int line) {
  var lo = 0, hi = chunks.length - 1;
  while (lo < hi) {
    final mid = (lo + hi + 1) >> 1;
    if (chunks[mid].startLine <= line) {
      lo = mid;
    } else {
      hi = mid - 1;
    }
  }
  return lo;
}

/// GitHub-style anchor for a heading title (`#my-heading`): lowercase,
/// punctuation dropped, spaces to hyphens.
String mdSlug(String title) => title
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s_-]', unicode: true), '')
    .trim()
    .replaceAll(RegExp(r'\s'), '-');
