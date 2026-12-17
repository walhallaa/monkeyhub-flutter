import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/layout.dart';
import '../../theme/theme_scope.dart';
import '../../ui/foundation/caps.dart';
import '../../widgets/app_spinner.dart';
import '../../media/file_meta.dart' show fileExtensionOf;
import '../viewer_controller.dart';
import '../viewer_kind.dart';
import 'code_find_adapter.dart';
import 'code_surface.dart';
import 'text_encoding.dart';

/// Extensions of "text" files that are really machine output: alignment
/// matters in them, so they keep the monospace face even though they are
/// [ViewerKind.text].
const _monoTextExtensions = {'log', 'out', 'err', 'diff', 'patch', 'nfo', 'srt', 'vtt', 'sub'};

/// Plain text and source code in `re_editor`: read-only until Edit, then a
/// real editor.
///
/// Decisions worth knowing:
///  * Gutter: always for code; for prose `.txt` only where there is a
///    pointer (desktop, web). On a phone a numbered gutter eats ~40pt of a
///    ~390pt line and a letter or a note is not read by line number; logs
///    and diffs ([_monoTextExtensions]) keep it on every device because
///    "line 212" is how they are discussed.
///  * Wrap: on for text (prose), off for code (indentation is structure; a
///    wrapped line breaks the shape), toggled from the more menu.
///  * Face: monospace for code and machine output, the theme's reading face
///    for prose. (`theme.mono` is deliberately proportional in several
///    themes, so the bundled JetBrains Mono comes from `codeStyle`.)
///  * Big files: re_editor virtualizes by line and highlights in its own
///    isolate, so the whole file renders; only decoding (>256 KB) goes
///    through `compute()`.
class TextBody extends StatefulWidget {
  const TextBody({super.key, required this.ctx});

  final ViewerBodyContext ctx;

  @override
  State<TextBody> createState() => _TextBodyState();
}

class _TextBodyState extends State<TextBody> {
  CodeLineEditingController? _code;
  CodeFindController? _findController;
  CodeViewerFind? _find;
  final FocusNode _focus = FocusNode(debugLabel: 'TextBody');

  DecodedText? _decoded;
  String _original = '';
  late bool _wrap;
  late double _fontSize;
  late bool _isCode;
  late bool _mono;
  late bool _lineNumbers;
  String? _language;
  int _lastLineCount = -1;
  Timer? _dirtyTimer;
  AppLocalizations? _l10n;
  final Completer<void> _ready = Completer<void>();

  ViewerController get _ctl => widget.ctx.controller;

  @override
  void initState() {
    super.initState();
    final name = widget.ctx.fileName;
    final ext = fileExtensionOf(name.toLowerCase());
    _isCode = widget.ctx.kind == ViewerKind.code;
    _language = _isCode ? codeLanguageFor(name) : null;
    _mono = _isCode || _monoTextExtensions.contains(ext);
    _lineNumbers = _isCode || _monoTextExtensions.contains(ext) || Caps.hover;
    _wrap = !_isCode;
    _fontSize = Caps.touchFirst ? 15 : 13.5;
    if (!_isCode && !_mono) _fontSize = Caps.touchFirst ? 17 : 15;

    _ctl.addListener(_onController);
    _ctl.configure(
      editable: true,
      exportEdited: _export,
      actions: _actions(),
    );
    _decode();
  }

  Future<void> _decode() async {
    final d = await decodeTextAsync(widget.ctx.bytes);
    if (!mounted) return;
    final code = CodeLineEditingController.fromText(
      d.text,
      const CodeLineOptions(indentSize: 2),
    );
    final findC = CodeFindController(code);
    setState(() {
      _decoded = d;
      _original = d.text;
      _code = code;
      _findController = findC;
      _find = CodeViewerFind(findC, code);
    });
    _ctl.configure(
      editable: true,
      find: _find,
      exportEdited: _export,
      actions: _actions(),
    );
    code.addListener(_onCode);
    _updateStatus(force: true);
    _ready.complete();
  }

  Future<Uint8List> _export() async {
    await _ready.future;
    final d = _decoded!;
    return encodeText(
      _code!.text,
      encoding: d.encoding,
      bom: d.hadBom,
      lineEnding: d.lineEnding,
    );
  }

  List<ViewerMenuAction> _actions() {
    final l = _l10n;
    if (l == null) return const [];
    return [
      ViewerMenuAction(
        label: _wrap ? l.fileViewerTextWrapOff : l.fileViewerTextWrapOn,
        icon: _wrap
            ? CupertinoIcons.arrow_right_to_line
            : CupertinoIcons.arrow_turn_down_left,
        onSelected: () {
          setState(() => _wrap = !_wrap);
          _ctl.actions = _actions();
        },
      ),
    ];
  }

  bool _editing = false;

  void _onController() {
    if (_ctl.editing == _editing) return;
    _editing = _ctl.editing;
    setState(() {});
    if (_editing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _editing) _focus.requestFocus();
      });
    } else {
      _focus.unfocus();
      _code?.cancelSelection();
    }
  }

  void _onCode() {
    _updateStatus();
    if (!_editing) return;
    // Cheap signal first so the Edited tag appears on the first keystroke,
    // exact comparison once typing pauses (undoing back to the original, or
    // retyping what was deleted, must clear it again).
    if (_code!.canUndo && !_ctl.dirty) _ctl.markDirty();
    _dirtyTimer?.cancel();
    _dirtyTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _ctl.markDirty(_code!.text != _original);
    });
  }

  void _updateStatus({bool force = false}) {
    final l = _l10n;
    final d = _decoded;
    final code = _code;
    if (l == null || d == null || code == null) return;
    final n = code.lineCount;
    if (!force && n == _lastLineCount) return;
    _lastLineCount = n;
    var s = l.fileViewerTextStatus(d.encoding.label, n);
    if (d.lineEnding == LineEnding.crlf) s = '$s · CRLF';
    _ctl.status = s;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = _l10n == null;
    _l10n = AppLocalizations.of(context);
    if (first) {
      _ctl.actions = _actions();
      _updateStatus(force: true);
    }
  }

  @override
  void dispose() {
    _dirtyTimer?.cancel();
    _ctl.removeListener(_onController);
    _find?.dispose();
    _code?.removeListener(_onCode);
    _findController?.dispose();
    _code?.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _zoom(double delta) {
    setState(() => _fontSize =
        (_fontSize + delta).clamp(kCodeMinFont, kCodeMaxFont).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    if (code == null) {
      return Center(child: AppSpinner(color: ThemeScope.of(context).inkMuted));
    }
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final mod = Caps.macOS;
    Widget surface = CodeSurface(
      controller: code,
      findController: _findController!,
      focusNode: _focus,
      readOnly: !_editing,
      wrap: _wrap,
      lineNumbers: _lineNumbers,
      fontSize: _fontSize,
      onFontSize: (v) => setState(() => _fontSize = v),
      languageId: _language,
      monospace: _mono,
      autocompleteSymbols: _isCode,
      bottomPadding: edgeToEdgeBottom(context, 24),
    );
    surface = CallbackShortcuts(
      bindings: {
        for (final k in [LogicalKeyboardKey.equal, LogicalKeyboardKey.numpadAdd])
          SingleActivator(k, meta: mod, control: !mod): () => _zoom(1),
        for (final k in [LogicalKeyboardKey.minus, LogicalKeyboardKey.numpadSubtract])
          SingleActivator(k, meta: mod, control: !mod): () => _zoom(-1),
        SingleActivator(LogicalKeyboardKey.digit0, meta: mod, control: !mod): () =>
            setState(() => _fontSize = _isCode ? 13.5 : 15),
      },
      child: surface,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: kb),
      child: surface,
    );
  }
}
