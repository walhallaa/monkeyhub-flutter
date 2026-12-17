import 'package:flutter/material.dart'
    show AdaptiveTextSelectionToolbar, ContextMenuButtonItem, ContextMenuButtonType;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart';

import '../../theme/app_theme.dart' show FormattingSurface;
import '../../theme/layout.dart';
import '../../theme/theme_preference.dart' show AppThemeBrightness;
import '../../theme/theme_scope.dart';
import 'highlight_theme.dart';

/// Smallest and largest font size pinch / ⌘± can reach.
const double kCodeMinFont = 10;
const double kCodeMaxFont = 30;

/// The one `re_editor` surface the text, code and markdown-source views
/// share: themed from the app tokens, transparent over the shell's
/// background, with an optional line-number gutter, pinch-to-zoom on touch
/// and the platform's own selection toolbar.
///
/// It is deliberately a thin styling layer: the controller, find controller
/// and focus node are owned by the caller (the bodies talk to them for
/// find, dirty tracking and export).
class CodeSurface extends StatefulWidget {
  const CodeSurface({
    super.key,
    required this.controller,
    required this.findController,
    required this.focusNode,
    required this.readOnly,
    required this.wrap,
    required this.lineNumbers,
    required this.fontSize,
    required this.onFontSize,
    this.languageId,
    this.monospace = true,
    this.autocompleteSymbols = false,
    this.onChanged,
    this.bottomPadding,
  });

  final CodeLineEditingController controller;
  final CodeFindController findController;
  final FocusNode focusNode;
  final bool readOnly;
  final bool wrap;
  final bool lineNumbers;
  final double fontSize;

  /// Pinch / keyboard zoom asks for this size; the owner decides and
  /// rebuilds with it.
  final ValueChanged<double> onFontSize;

  /// A `codeLanguageFor` id; null renders without colours.
  final String? languageId;

  /// Monospace face (code, logs) or the theme's reading face (prose .txt).
  final bool monospace;
  final bool autocompleteSymbols;
  final ValueChanged<CodeLineEditingValue>? onChanged;

  /// Space under the last line; defaults to the edge-to-edge inset.
  final double? bottomPadding;

  @override
  State<CodeSurface> createState() => _CodeSurfaceState();
}

class _CodeSurfaceState extends State<CodeSurface> {
  late final MobileSelectionToolbarController _toolbar =
      MobileSelectionToolbarController(builder: _buildToolbar);

  CodeHighlightTheme? _hl;
  Object? _hlKey;

  // Two-finger pinch, tracked from raw pointers so it never enters the
  // gesture arena (a scale recognizer there would fight the editor's own
  // scroll and selection drags).
  final Map<int, Offset> _pointers = {};
  double? _pinchStartDistance;
  double _pinchStartSize = 14;

  Widget _buildToolbar({
    required BuildContext context,
    required TextSelectionToolbarAnchors anchors,
    required CodeLineEditingController controller,
    required VoidCallback onDismiss,
    required VoidCallback onRefresh,
  }) {
    final selected = !controller.selection.isCollapsed;
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: anchors,
      buttonItems: [
        if (selected)
          ContextMenuButtonItem(
            type: ContextMenuButtonType.copy,
            onPressed: () {
              controller.copy();
              onDismiss();
            },
          ),
        if (selected && !widget.readOnly)
          ContextMenuButtonItem(
            type: ContextMenuButtonType.cut,
            onPressed: () {
              controller.cut();
              onDismiss();
            },
          ),
        if (!widget.readOnly)
          ContextMenuButtonItem(
            type: ContextMenuButtonType.paste,
            onPressed: () {
              controller.paste();
              onDismiss();
            },
          ),
        if (!controller.isAllSelected)
          ContextMenuButtonItem(
            type: ContextMenuButtonType.selectAll,
            onPressed: () {
              controller.selectAll();
              onRefresh();
            },
          ),
      ],
    );
  }

  void _down(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.touch) return;
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2) {
      _pinchStartDistance = _distance();
      _pinchStartSize = widget.fontSize;
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    final start = _pinchStartDistance;
    if (_pointers.length != 2 || start == null || start < 1) return;
    final next = (_pinchStartSize * _distance() / start)
        .clamp(kCodeMinFont, kCodeMaxFont)
        .toDouble();
    // Half-point steps: each change relayouts the whole visible text.
    final snapped = (next * 2).round() / 2;
    if (snapped != widget.fontSize) widget.onFontSize(snapped);
  }

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length < 2) _pinchStartDistance = null;
  }

  double _distance() {
    final v = _pointers.values.toList();
    return (v[0] - v[1]).distance;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final isLight = theme.isLight;
    final key = Object.hash(widget.languageId, isLight, theme.ink);
    if (key != _hlKey) {
      _hlKey = key;
      _hl = codeHighlightThemeFor(widget.languageId,
          isLight: isLight, ink: theme.ink);
    }

    final face = widget.monospace
        ? theme.codeStyle(theme.body)
        : theme.body;
    final size = widget.fontSize;
    final style = CodeEditorStyle(
      fontSize: size,
      fontFamily: face.fontFamily,
      fontFamilyFallback: face.fontFamilyFallback,
      fontHeight: widget.monospace ? 1.45 : 1.5,
      textColor: theme.ink,
      hintTextColor: theme.inkMuted,
      backgroundColor: const Color(0x00000000),
      selectionColor: theme.accent.withValues(alpha: 0.38),
      highlightColor: theme.accent.withValues(alpha: 0.2),
      cursorColor: theme.accent,
      cursorLineColor: null,
      codeTheme: _hl,
    );

    final numberStyle = theme.monoTiny.copyWith(
      fontFamily: face.fontFamily,
      fontSize: size * 0.82,
      letterSpacing: 0,
      height: 1.45 * size / (size * 0.82),
      color: theme.inkMuted.withValues(alpha: 0.7),
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final bottom = widget.bottomPadding ?? edgeToEdgeBottom(context, 24);
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: CodeEditor(
        controller: widget.controller,
        findController: widget.findController,
        focusNode: widget.focusNode,
        readOnly: widget.readOnly,
        showCursorWhenReadOnly: false,
        autofocus: false,
        wordWrap: widget.wrap,
        autocompleteSymbols: widget.autocompleteSymbols,
        style: style,
        onChanged: widget.onChanged,
        toolbarController: _toolbar,
        chunkAnalyzer: const NonCodeChunkAnalyzer(),
        padding: EdgeInsets.fromLTRB(
            widget.lineNumbers ? 6 : 16, 12, 16, bottom),
        verticalScrollbarWidth: 8,
        horizontalScrollbarHeight: 8,
        indicatorBuilder: widget.lineNumbers
            ? (context, editing, chunk, notifier) => Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: DefaultCodeLineNumber(
                    controller: editing,
                    notifier: notifier,
                    textStyle: numberStyle,
                    focusedTextStyle:
                        numberStyle.copyWith(color: theme.inkSoft),
                  ),
                )
            : null,
      ),
    );
  }
}
