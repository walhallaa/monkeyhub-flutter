import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' show Material, MaterialType, SelectionArea;
import 'package:flutter/widgets.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart' as md;
import 'package:markdown/markdown.dart' as mdp;

import '../../l10n/generated/app_localizations.dart';
import '../../services/link_opener.dart';
import '../../theme/app_theme.dart' show AppTheme, FormattingSurface;
import '../../theme/layout.dart';
import '../../theme/motion.dart' show MotionScope;
import '../../theme/theme_preference.dart' show AppThemeBrightness;
import '../../theme/theme_scope.dart';
import 'highlight_theme.dart';
import 'markdown_chunks.dart';
import 'markdown_toolbar.dart';

/// Past this many characters the document is laid out lazily (a
/// `ListView.builder` of chunks) instead of as one column.
const int kMdLazyThreshold = 200 * 1024;

/// Reading column width. Wider windows centre it: ~75 characters a line is
/// the comfortable measure for prose.
const double kMdReadingWidth = 720;

/// The markdown style sheet from the app's tokens.
///
/// Body text uses `ink` (not the dimmer `body` colour, which is a UI
/// secondary) because this is long-form reading. Headings step down by
/// scale and weight rather than colour; the blockquote bar and links carry
/// the accent; code and inline code sit on `surfaceSunken`.
md.MarkdownStyleSheet markdownStyleSheet(AppTheme theme) {
  final base = theme.body.copyWith(
    fontSize: 16.5,
    height: 1.55,
    letterSpacing: -0.2,
    color: theme.ink,
  );
  TextStyle h(double size, FontWeight w, {double height = 1.25, Color? color}) =>
      base.copyWith(
        fontSize: size,
        fontWeight: w,
        height: height,
        letterSpacing: size > 20 ? -0.5 : -0.3,
        color: color ?? theme.ink,
      );
  final code = theme.codeStyle(base).copyWith(
        fontSize: 14,
        height: 1.45,
        letterSpacing: 0,
      );
  return md.MarkdownStyleSheet(
    p: base,
    pPadding: const EdgeInsets.only(bottom: 6),
    a: base.copyWith(
      color: theme.accent,
      decoration: TextDecoration.underline,
      decorationColor: theme.accent.withValues(alpha: 0.4),
    ),
    h1: h(30, FontWeight.w700, height: 1.18),
    h1Padding: const EdgeInsets.only(top: 14, bottom: 4),
    h2: h(24, FontWeight.w700, height: 1.22),
    h2Padding: const EdgeInsets.only(top: 14, bottom: 2),
    h3: h(20, FontWeight.w600),
    h3Padding: const EdgeInsets.only(top: 10),
    h4: h(17.5, FontWeight.w600),
    h5: h(16.5, FontWeight.w600, color: theme.inkSoft),
    h6: h(15, FontWeight.w600, color: theme.inkMuted),
    em: base.copyWith(fontStyle: FontStyle.italic),
    strong: base.copyWith(fontWeight: FontWeight.w700),
    del: base.copyWith(
      decoration: TextDecoration.lineThrough,
      color: theme.inkMuted,
    ),
    code: code.copyWith(
      color: theme.ink,
      backgroundColor: theme.surfaceSunken,
    ),
    codeblockPadding: const EdgeInsets.all(14),
    codeblockDecoration: BoxDecoration(
      color: theme.surfaceSunken,
      borderRadius: BorderRadius.circular(theme.radiusMd),
    ),
    blockquote: base.copyWith(color: theme.inkSoft),
    blockquotePadding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
    blockquoteDecoration: BoxDecoration(
      border: Border(left: BorderSide(color: theme.accent, width: 3)),
    ),
    listBullet: base.copyWith(color: theme.inkSoft),
    listIndent: 20,
    listBulletPadding: const EdgeInsets.only(right: 4),
    blockSpacing: 8,
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: theme.divider, width: 1)),
    ),
    tableHead: base.copyWith(fontWeight: FontWeight.w600, fontSize: 15),
    tableBody: base.copyWith(fontSize: 15),
    tableBorder: TableBorder.all(
      color: theme.divider,
      width: 1,
      borderRadius: BorderRadius.circular(theme.radiusSm),
    ),
    tableCellsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    tableCellsDecoration: const BoxDecoration(),
    tableHeadCellsDecoration: BoxDecoration(color: theme.surfaceSunken),
    tableColumnWidth: const IntrinsicColumnWidth(),
  );
}

/// Rendered markdown: chunked, selectable across blocks, with heading
/// navigation. The widget behind both the viewer's default mode and the
/// live preview in edit mode.
class MarkdownRendered extends StatefulWidget {
  const MarkdownRendered({
    super.key,
    required this.text,
    this.bottomPadding,
    this.horizontalPadding = 20,
  });

  final String text;
  final double? bottomPadding;
  final double horizontalPadding;

  @override
  State<MarkdownRendered> createState() => MarkdownRenderedState();
}

class MarkdownRenderedState extends State<MarkdownRendered> {
  late List<MdChunk> _chunks;
  late List<MdHeading> _headings;
  late List<GlobalKey> _keys;
  late List<int> _cumulative; // characters before chunk i
  final ScrollController _scroll = ScrollController();
  bool _lazy = false;

  List<MdHeading> get headings => _headings;
  int get chunkCount => _chunks.length;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(MarkdownRendered oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _prepare();
  }

  void _prepare() {
    _lazy = widget.text.length > kMdLazyThreshold;
    _chunks = splitMarkdown(widget.text);
    _headings = mdHeadings(widget.text);
    _keys = List.generate(_chunks.length, (_) => GlobalKey());
    var n = 0;
    _cumulative = [
      for (final c in _chunks) () {
        final at = n;
        n += c.source.length;
        return at;
      }()
    ];
    _total = n == 0 ? 1 : n;
  }

  int _total = 1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls so [heading] is at the top.
  void scrollToHeading(MdHeading heading) =>
      scrollToLine(heading.line);

  void scrollToLine(int line) =>
      scrollToChunk(chunkIndexForLine(_chunks, line));

  void scrollToChunk(int index) {
    if (!_scroll.hasClients) return;
    final motion = MotionScope.of(context);
    void settle() {
      final ctx = _keys[index].currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0,
        duration: motion.d(const Duration(milliseconds: 320)),
        curve: Curves.easeOutCubic,
      );
    }

    if (_keys[index].currentContext != null) {
      settle();
      return;
    }
    // Lazy list and the chunk is not built: jump to a proportional estimate,
    // then refine once it exists.
    final pos = _scroll.position;
    final target = pos.maxScrollExtent * (_cumulative[index] / _total);
    _scroll.jumpTo(target.clamp(0, pos.maxScrollExtent).toDouble());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) settle();
    });
  }

  /// Chunk indices (with repeats per match) of case-insensitive [query]
  /// hits in the source, for the find bar.
  List<int> matchLines(String query) {
    if (query.isEmpty) return const [];
    final q = query.toLowerCase();
    final out = <int>[];
    final lines = widget.text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i].toLowerCase();
      for (var at = l.indexOf(q); at >= 0; at = l.indexOf(q, at + q.length)) {
        out.add(i);
      }
    }
    return out;
  }

  void _onTapLink(String text, String? href, String title) {
    if (href == null || href.isEmpty) return;
    if (href.startsWith('#')) {
      final slug = href.substring(1).toLowerCase();
      for (final h in _headings) {
        if (mdSlug(h.title) == slug) {
          scrollToHeading(h);
          return;
        }
      }
      return;
    }
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    // Only absolute web-ish links leave the document; a relative path points
    // into a folder this viewer does not have.
    if (const {'http', 'https', 'mailto', 'tel'}.contains(uri.scheme)) {
      LinkOpener.open(context, href);
    }
  }

  Widget _image(AppTheme theme, Uri uri, String? title, String? alt) {
    final l10n = AppLocalizations.of(context);
    Widget placeholder() => Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: theme.surfaceSunken,
            borderRadius: BorderRadius.circular(theme.radiusMd),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.photo, size: 18, color: theme.inkMuted),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  (alt != null && alt.isNotEmpty)
                      ? alt
                      : l10n.fileViewerMdImageUnavailable,
                  style: theme.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
    if (uri.scheme != 'http' && uri.scheme != 'https') return placeholder();
    return ClipRRect(
      borderRadius: BorderRadius.circular(theme.radiusMd),
      child: Image.network(
        uri.toString(),
        fit: BoxFit.contain,
        semanticLabel: alt,
        errorBuilder: (_, _, _) => placeholder(),
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : SizedBox(
                height: 120,
                child: ColoredBox(color: theme.surfaceSunken),
              ),
      ),
    );
  }

  Widget _chunk(BuildContext context, AppTheme theme, md.MarkdownStyleSheet sheet,
      int i) {
    final source = _chunks[i].source;
    return KeyedSubtree(
      key: _keys[i],
      child: md.MarkdownBody(
        data: source,
        styleSheet: sheet,
        // The sheet is complete; skip the Material-theme fallback entirely.
        styleSheetTheme: md.MarkdownStyleSheetBaseTheme.cupertino,
        extensionSet: mdp.ExtensionSet.gitHubWeb,
        softLineBreak: false,
        onTapLink: _onTapLink,
        imageBuilder: (uri, title, alt) => _image(theme, uri, title, alt),
        syntaxHighlighter: _FenceHighlighter(source, theme, sheet),
        checkboxBuilder: (checked) => Padding(
          padding: const EdgeInsets.only(right: 6, top: 2),
          child: Icon(
            checked
                ? CupertinoIcons.checkmark_square_fill
                : CupertinoIcons.square,
            size: 20,
            color: checked ? theme.accent : theme.inkMuted,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final sheet = markdownStyleSheet(theme);
    final bottom = widget.bottomPadding ?? edgeToEdgeBottom(context, 32);
    return LayoutBuilder(builder: (context, c) {
      final side = ((c.maxWidth - kMdReadingWidth) / 2)
          .clamp(widget.horizontalPadding, double.infinity)
          .toDouble();
      final padding = EdgeInsets.fromLTRB(side, 16, side, bottom);
      final Widget list = _lazy
          ? ListView.builder(
              controller: _scroll,
              padding: padding,
              itemCount: _chunks.length,
              itemBuilder: (context, i) => _chunk(context, theme, sheet, i),
            )
          : SingleChildScrollView(
              controller: _scroll,
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < _chunks.length; i++)
                    _chunk(context, theme, sheet, i),
                ],
              ),
            );
      // Material(transparency): without a Material ancestor the markdown's
      // Text.rich spans fall back to Flutter's yellow debug underline.
      return Material(
        type: MaterialType.transparency,
        child: SelectionArea(child: list),
      );
    });
  }
}

/// Highlights fenced code blocks. The markdown package hands a highlighter
/// only the code, not the fence's language, so the language is found by
/// matching the code against the chunk's own fences.
class _FenceHighlighter implements md.SyntaxHighlighter {
  _FenceHighlighter(String source, this.theme, this.sheet) {
    final re = RegExp(r'^[ ]{0,3}(`{3,}|~{3,})[ \t]*([\w+#.-]*)[^\n]*\n([\s\S]*?)^[ ]{0,3}\1',
        multiLine: true);
    for (final m in re.allMatches(source)) {
      var body = m.group(3)!;
      if (body.endsWith('\n')) body = body.substring(0, body.length - 1);
      final lang = m.group(2)!;
      if (lang.isNotEmpty) _lang[body] = lang;
    }
  }

  final AppTheme theme;
  final md.MarkdownStyleSheet sheet;
  final Map<String, String> _lang = {};

  @override
  TextSpan format(String source) {
    final base = (sheet.code ?? const TextStyle()).copyWith(
      backgroundColor: const Color(0x00000000),
      color: theme.ink,
      fontSize: 13.5,
    );
    final lang = _lang[source];
    final span = lang == null
        ? null
        : highlightSpan(source, lang, base: base, isLight: theme.isLight);
    return span ?? TextSpan(text: source, style: base);
  }
}
