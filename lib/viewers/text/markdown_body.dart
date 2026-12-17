import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/layout.dart';
import '../../theme/theme_scope.dart';
import '../../ui/foundation/caps.dart';
import '../../widgets/adaptive_sheet.dart';
import '../../widgets/app_spinner.dart';
import '../../widgets/ios_kit.dart';
import '../../widgets/sheet_kit.dart';
import '../viewer_controller.dart';
import 'code_find_adapter.dart';
import 'code_surface.dart';
import 'markdown_rendered.dart';
import 'markdown_toolbar.dart';
import 'text_encoding.dart';

enum _Pane { write, preview }

/// Markdown: a typeset reading view by default, the source in a real editor
/// behind Edit.
///
///  * Reading: [MarkdownRendered] (chunked, lazy past 200 KB, selectable
///    across blocks, centred in a 720pt column), a "Contents" menu entry
///    from three headings up.
///  * Editing: the source in `re_editor` with markdown highlighting and a
///    formatting bar above the keyboard. On a wide window (expanded
///    breakpoint) the live preview sits beside it; on a phone a Write /
///    Preview switch swaps the one pane, because two half-width panes of
///    prose are worse than one full-width one.
///  * Done returns to reading, showing what was typed.
class MarkdownBody extends StatefulWidget {
  const MarkdownBody({super.key, required this.ctx});

  final ViewerBodyContext ctx;

  @override
  State<MarkdownBody> createState() => _MarkdownBodyState();
}

class _MarkdownBodyState extends State<MarkdownBody> {
  DecodedText? _decoded;
  String _text = '';
  String _original = '';
  String _previewText = '';
  List<MdHeading> _headings = const [];
  int _lineCount = 0;

  CodeLineEditingController? _code;
  CodeFindController? _findController;
  CodeViewerFind? _codeFind;
  late final _MdFind _find = _MdFind(this);
  final FocusNode _focus = FocusNode(debugLabel: 'MarkdownBody');
  final GlobalKey<MarkdownRenderedState> _rendered = GlobalKey();
  final GlobalKey<MarkdownRenderedState> _preview = GlobalKey();

  bool _editing = false;
  _Pane _pane = _Pane.write;
  double _fontSize = Caps.touchFirst ? 15 : 13.5;
  Timer? _dirtyTimer;
  Timer? _previewTimer;
  AppLocalizations? _l10n;
  final Completer<void> _ready = Completer<void>();

  ViewerController get _ctl => widget.ctx.controller;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_onController);
    _ctl.configure(editable: true, exportEdited: _export);
    _decode();
  }

  Future<void> _decode() async {
    final d = await decodeTextAsync(widget.ctx.bytes);
    if (!mounted) return;
    setState(() {
      _decoded = d;
      _setText(d.text);
      _original = d.text;
    });
    _ctl.configure(editable: true, find: _find, exportEdited: _export);
    _publish();
    _ready.complete();
  }

  void _setText(String t) {
    _text = t;
    _headings = mdHeadings(t);
    var n = 1;
    for (var i = t.indexOf('\n'); i >= 0; i = t.indexOf('\n', i + 1)) {
      n++;
    }
    _lineCount = n;
  }

  /// Status line and menu entries: they depend on the text and the language.
  void _publish() {
    final l = _l10n, d = _decoded;
    if (l == null || d == null) return;
    var s = l.fileViewerTextStatus(d.encoding.label, _lineCount);
    if (d.lineEnding == LineEnding.crlf) s = '$s · CRLF';
    _ctl.status = s;
    _ctl.actions = [
      if (_headings.length >= 3 && !_editing)
        ViewerMenuAction(
          label: l.fileViewerMdContents,
          icon: CupertinoIcons.list_bullet_indent,
          onSelected: _showContents,
        ),
    ];
  }

  Future<Uint8List> _export() async {
    await _ready.future;
    final d = _decoded!;
    return encodeText(
      _code?.text ?? _text,
      encoding: d.encoding,
      bom: d.hadBom,
      lineEnding: d.lineEnding,
    );
  }

  void _showContents() {
    final l = AppLocalizations.of(context);
    showAdaptiveSheet<void>(
      context,
      builder: (sheet) => SheetFrame(
        title: l.fileViewerMdContents,
        child: SheetScrollBody(
          child: SheetGroup(
            children: [
              for (final h in _headings)
                GroupedRow(
                  title: '${'\u2003' * (h.level - 1)}${h.title}',
                  onTap: () {
                    Navigator.of(sheet).maybePop();
                    // After the sheet's pop frame, so the scroll is not
                    // fighting the route transition.
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _rendered.currentState?.scrollToHeading(h);
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- edit mode ---------------------------------------------------------

  void _onController() {
    if (_ctl.editing == _editing) return;
    if (_ctl.editing) {
      setState(() {
        _editing = true;
        _ensureEditor();
        _previewText = _text;
        _pane = _Pane.write;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _editing) _focus.requestFocus();
      });
      _publish();
      return;
    }
    // Leaving: drop focus first and remove the editor a frame later, so its
    // caret-blink timer is stopped by the focus change before the widget is
    // disposed (re_editor otherwise ticks a disposed notifier).
    _focus.unfocus();
    _find.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _ctl.editing) return;
      setState(() {
        _editing = false;
        final code = _code;
        if (code != null) {
          final t = code.text;
          if (t != _text) _setText(t);
          _ctl.markDirty(t != _original);
        }
      });
      _publish();
    });
  }

  void _ensureEditor() {
    if (_code != null) return;
    final code = CodeLineEditingController.fromText(
      _text,
      const CodeLineOptions(indentSize: 2),
    );
    _code = code;
    _findController = CodeFindController(code);
    _codeFind = CodeViewerFind(_findController!, code);
    code.addListener(_onCode);
  }

  void _onCode() {
    if (!_editing) return;
    if (_code!.canUndo && !_ctl.dirty) _ctl.markDirty();
    _dirtyTimer?.cancel();
    _dirtyTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _ctl.markDirty(_code!.text != _original);
    });
    // Live preview, debounced: re-chunking a big document per keystroke
    // would make typing the thing that stutters.
    _previewTimer?.cancel();
    final wait = _text.length > kMdLazyThreshold ? 900 : 250;
    _previewTimer = Timer(Duration(milliseconds: wait), () {
      if (!mounted || !_editing) return;
      final t = _code!.text;
      if (t != _previewText) setState(() => _previewText = t);
    });
  }

  // Formatting bar ---------------------------------------------------------

  int _flat(String t, int line, int col) {
    var at = 0;
    for (var i = 0; i < line; i++) {
      final n = t.indexOf('\n', at);
      if (n < 0) return t.length;
      at = n + 1;
    }
    return at + col;
  }

  CodeLinePosition _pos(String t, int off) {
    var line = 0, start = 0;
    for (var i = t.indexOf('\n'); i >= 0 && i < off; i = t.indexOf('\n', i + 1)) {
      line++;
      start = i + 1;
    }
    return CodeLinePosition(index: line, offset: off - start);
  }

  void _format(MdEdit Function(String text, int start, int end) transform) {
    final code = _code;
    if (code == null) return;
    final text = code.text;
    final sel = code.selection;
    var s = _flat(text, sel.startIndex, sel.startOffset);
    var e = _flat(text, sel.endIndex, sel.endOffset);
    s = s.clamp(0, text.length);
    e = e.clamp(s, text.length);
    final edit = transform(text, s, e);
    final a = _pos(text, edit.replaceStart), b = _pos(text, edit.replaceEnd);
    code.replaceSelection(
      edit.replacement,
      CodeLineSelection(
        baseIndex: a.index,
        baseOffset: a.offset,
        extentIndex: b.index,
        extentOffset: b.offset,
      ),
    );
    final after = edit.applyTo(text);
    final p = _pos(after, edit.selStart), q = _pos(after, edit.selEnd);
    code.selection = CodeLineSelection(
      baseIndex: p.index,
      baseOffset: p.offset,
      extentIndex: q.index,
      extentOffset: q.offset,
    );
    _focus.requestFocus();
  }

  Widget _formatBar(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    final code = _code!;
    Widget b(IconData icon, String label, VoidCallback? onTap) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: GlassIconButton(
            icon: icon,
            semanticLabel: label,
            onTap: onTap,
            size: 44,
            iconSize: 19,
            still: true,
          ),
        );
    final bottom = MediaQuery.viewInsetsOf(context).bottom > 0
        ? 6.0
        : MediaQuery.paddingOf(context).bottom + 6;
    // CodeEditorTapRegion: a tap outside the editor collapses its selection,
    // and these buttons act on that selection.
    return CodeEditorTapRegion(
      child: DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(top: BorderSide(color: theme.divider, width: 0.5)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, 6, 8, bottom),
        child: SizedBox(
          height: 44,
          // The bar must never take focus from the editor: losing focus
          // collapses its selection, and the buttons act on that selection.
          child: ExcludeFocus(
            child: ListenableBuilder(
            listenable: code,
            builder: (context, _) => ListView(
              scrollDirection: Axis.horizontal,
              children: [
                b(CupertinoIcons.bold, l.fileViewerMdToolBold,
                    () => _format((t, s, e) => mdWrapInline(t, s, e, '**'))),
                b(CupertinoIcons.italic, l.fileViewerMdToolItalic,
                    () => _format((t, s, e) => mdWrapInline(t, s, e, '*'))),
                b(CupertinoIcons.textformat_size, l.fileViewerMdToolHeading,
                    () => _format(mdCycleHeading)),
                b(CupertinoIcons.list_bullet, l.fileViewerMdToolBullets,
                    () => _format((t, s, e) => mdToggleLines(t, s, e, MdListKind.bullet))),
                b(CupertinoIcons.list_number, l.fileViewerMdToolNumbered,
                    () => _format((t, s, e) => mdToggleLines(t, s, e, MdListKind.numbered))),
                b(CupertinoIcons.checkmark_square, l.fileViewerMdToolTasks,
                    () => _format((t, s, e) => mdToggleLines(t, s, e, MdListKind.task))),
                b(CupertinoIcons.link, l.fileViewerMdToolLink,
                    () => _format(mdInsertLink)),
                b(CupertinoIcons.chevron_left_slash_chevron_right,
                    l.fileViewerMdToolCode, () => _format(mdCode)),
                b(CupertinoIcons.text_quote, l.fileViewerMdToolQuote,
                    () => _format((t, s, e) => mdToggleLines(t, s, e, MdListKind.quote))),
                b(CupertinoIcons.arrow_uturn_left, l.fileViewerMdToolUndo,
                    code.canUndo ? code.undo : null),
                b(CupertinoIcons.arrow_uturn_right, l.fileViewerMdToolRedo,
                    code.canRedo ? code.redo : null),
              ],
            ),
          ),
          ),
        ),
      ),
    ));
  }

  // Lifecycle --------------------------------------------------------------

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = _l10n == null;
    _l10n = AppLocalizations.of(context);
    if (first) _publish();
  }

  @override
  void dispose() {
    _dirtyTimer?.cancel();
    _previewTimer?.cancel();
    _ctl.removeListener(_onController);
    _find.dispose();
    _codeFind?.dispose();
    _code?.removeListener(_onCode);
    _findController?.dispose();
    _code?.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Build ------------------------------------------------------------------

  Widget _source(BuildContext context) => CodeSurface(
        controller: _code!,
        findController: _findController!,
        focusNode: _focus,
        readOnly: false,
        wrap: true,
        lineNumbers: false,
        fontSize: _fontSize,
        onFontSize: (v) => setState(() => _fontSize = v),
        languageId: 'markdown',
        monospace: true,
        bottomPadding: 24,
      );

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    if (_decoded == null) {
      return Center(child: AppSpinner(color: theme.inkMuted));
    }
    if (!_editing) {
      return MarkdownRendered(key: _rendered, text: _text);
    }
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    // Material(transparency): the segmented control and glass buttons draw
    // Text, which without a Material ancestor gets the yellow debug underline.
    return Material(
      type: MaterialType.transparency,
      child: Padding(
      padding: EdgeInsets.only(bottom: kb),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= Breakpoints.expanded) {
          return Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Expanded(child: _source(context)),
                    _formatBar(context),
                  ],
                ),
              ),
              Container(width: 0.5, color: theme.divider),
              Expanded(
                child: MarkdownRendered(
                  key: _preview,
                  text: _previewText,
                  bottomPadding: edgeToEdgeBottom(context, 32),
                ),
              ),
            ],
          );
        }
        final l = AppLocalizations.of(context);
        final write = _pane == _Pane.write;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: IosSegmentedControl<_Pane>(
                value: _pane,
                onChanged: (p) {
                  setState(() => _pane = p);
                  if (p == _Pane.write) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _editing) _focus.requestFocus();
                    });
                  } else {
                    _focus.unfocus();
                  }
                },
                segments: [
                  IosSegment(value: _Pane.write, label: l.fileViewerMdWrite),
                  IosSegment(value: _Pane.preview, label: l.fileViewerMdPreview),
                ],
              ),
            ),
            Expanded(
              child: write
                  ? _source(context)
                  : MarkdownRendered(
                      key: _preview,
                      text: _code!.text,
                    ),
            ),
            if (write) _formatBar(context),
          ],
        );
      }),
    ));
  }
}

/// The shell's find bar over markdown: in edit mode it IS re_editor's find
/// over the source; when reading it counts matches in the source text and
/// scrolls the rendered view to the block that holds the current one (the
/// rendered text itself is not re-coloured: a match can sit inside markup
/// that has no plain-text span to mark).
class _MdFind implements ViewerFind {
  _MdFind(this.owner);

  final _MarkdownBodyState owner;
  final ValueNotifier<FindStatus> _status = ValueNotifier(FindStatus.none);
  List<int> _lines = const [];
  int _current = 0;
  VoidCallback? _unhook;

  @override
  ValueListenable<FindStatus> get status => _status;

  void _attach() {
    final f = owner._codeFind;
    if (_unhook != null || f == null) return;
    void fwd() => _status.value = f.status.value;
    f.status.addListener(fwd);
    _unhook = () => f.status.removeListener(fwd);
  }

  @override
  void search(String query) {
    if (owner._editing && owner._codeFind != null) {
      _attach();
      owner._codeFind!.search(query);
      return;
    }
    final r = owner._rendered.currentState;
    _lines = r == null ? const [] : r.matchLines(query);
    _current = 0;
    _publish();
    if (_lines.isNotEmpty) r!.scrollToLine(_lines[0]);
  }

  void _publish() => _status.value = FindStatus(
        total: _lines.length,
        current: _lines.isEmpty ? 0 : _current + 1,
      );

  void _step(int d) {
    if (owner._editing && owner._codeFind != null) {
      d > 0 ? owner._codeFind!.next() : owner._codeFind!.previous();
      return;
    }
    if (_lines.isEmpty) return;
    _current = (_current + d) % _lines.length;
    if (_current < 0) _current += _lines.length;
    _publish();
    owner._rendered.currentState?.scrollToLine(_lines[_current]);
  }

  @override
  void next() => _step(1);

  @override
  void previous() => _step(-1);

  @override
  void clear() {
    _lines = const [];
    _current = 0;
    owner._codeFind?.clear();
    _unhook?.call();
    _unhook = null;
    _status.value = FindStatus.none;
  }

  void dispose() {
    _unhook?.call();
    _status.dispose();
  }
}
