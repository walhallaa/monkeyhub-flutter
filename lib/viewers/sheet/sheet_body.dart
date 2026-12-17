import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';

import '../../keyboard/focusable_tap.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/clipboard_actions.dart';
import '../../theme/app_theme.dart';
import '../../theme/layout.dart';
import '../../theme/theme_preference.dart' show AppThemeBrightness;
import '../../theme/theme_scope.dart';
import '../../widgets/action_buttons.dart';
import '../../widgets/app_spinner.dart';
import '../../widgets/empty_state.dart';
import '../viewer_controller.dart';
import 'sheet_data.dart';

/// CSV / TSV in a lazy, two-way scrolling grid: sticky header row, sticky row
/// numbers, tap-to-select cells, inline editing, find across every cell.
///
/// Rows are plain `List<String>` held in [SheetData] and painted on demand by
/// `TableView`, so 100k rows cost the same per frame as 100: only the cells
/// on screen exist. Row height is fixed, which is what lets "scroll this
/// match into view" be arithmetic instead of a layout query.
class SheetBody extends StatefulWidget {
  const SheetBody({super.key, required this.ctx});

  final ViewerBodyContext ctx;

  @override
  State<SheetBody> createState() => _SheetBodyState();
}

const double _kRowH = 34;
const double _kHeadH = 34;
const double _kMinCol = 64;
const double _kMaxCol = 320;

class _SheetBodyState extends State<SheetBody> {
  SheetData? _data;
  Object? _error;
  bool _header = false;
  bool _configured = false;

  /// Selected cell in source coordinates (row 0 is the file's first line).
  ({int row, int col})? _sel;
  ({int row, int col})? _editCell;

  List<double>? _widths;
  final ScrollController _v = ScrollController();
  final ScrollController _h = ScrollController();
  final FocusNode _focus = FocusNode(debugLabel: 'sheet');

  TextEditingController? _editText;
  FocusNode? _editFocus;

  late final _SheetFind _find = _SheetFind(this);
  Set<int> _matches = const {};
  int? _currentKey;

  String? _lastStatus;
  final Completer<void> _loaded = Completer<void>();

  ViewerController get _ctl => widget.ctx.controller;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_onController);
    loadSheetAsync(widget.ctx.bytes, widget.ctx.fileName).then((d) {
      if (!mounted) return;
      setState(() {
        _data = d;
        _header = d.looksLikeHeader;
      });
      _loaded.complete();
      _configure();
    }).catchError((Object e) {
      if (!mounted) return;
      setState(() => _error = e);
      if (!_loaded.isCompleted) _loaded.complete();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Menu labels are localized, which needs an InheritedWidget lookup that
    // initState may not do: so the one-time configure happens here.
    if (!_configured) {
      _configured = true;
      _configure();
    }
  }

  void _configure() {
    if (!_configured || !mounted) return;
    final l10n = AppLocalizations.of(context);
    _ctl.configure(
      editable: _data != null,
      exportEdited: () async {
        await _loaded.future;
        _commitEdit();
        return encodeSheet(_data!);
      },
      find: _find,
      actions: [
        ViewerMenuAction(
          label: l10n.fileViewerSheetFirstRowHeader,
          icon: _header
              ? CupertinoIcons.checkmark_square_fill
              : CupertinoIcons.square,
          onSelected: _toggleHeader,
        ),
      ],
    );
  }

  void _toggleHeader() {
    if (_data == null) return;
    _commitEdit();
    setState(() {
      _header = !_header;
      _sel = null;
      _widths = null;
    });
    _configure();
    _find.rerun();
  }

  void _onController() {
    if (!_ctl.editing && _editCell != null) _commitEdit();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctl.removeListener(_onController);
    _find.dispose();
    _v.dispose();
    _h.dispose();
    _focus.dispose();
    _editText?.dispose();
    _editFocus?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- geometry

  int get _firstDataRow => _header ? 1 : 0;
  int get _dataRows => math.max(0, _data!.rows.length - _firstDataRow);

  double get _numW {
    final digits = '${_data!.rows.length}'.length;
    return math.max(44, 22 + digits * 8.5);
  }

  /// Column widths from the content: the longest cell (and the header) in the
  /// first 200 rows, measured once. Proportional fonts make longest-by-length
  /// a good enough stand-in for widest, at one TextPainter pass per column.
  List<double> _measure(AppTheme theme) {
    final d = _data!;
    final style = theme.body.copyWith(fontSize: 13.5);
    final headStyle = theme.bodyEmph.copyWith(fontSize: 13.5);
    final end = math.min(d.rows.length, 200);
    final out = List<double>.filled(d.columns, _kMinCol);
    final tp = TextPainter(textDirection: TextDirection.ltr, maxLines: 1);
    for (var c = 0; c < d.columns; c++) {
      var longest = '';
      for (var r = _firstDataRow; r < end; r++) {
        final v = d.rows[r][c];
        if (v.length > longest.length) longest = v;
      }
      var w = 24.0;
      if (longest.isNotEmpty) {
        tp.text = TextSpan(
            text: longest.length > 60 ? longest.substring(0, 60) : longest,
            style: style);
        tp.layout();
        w = math.max(w, tp.width);
      }
      if (_header && d.rows.isNotEmpty) {
        final h = d.rows[0][c];
        tp.text = TextSpan(
            text: h.length > 60 ? h.substring(0, 60) : h, style: headStyle);
        tp.layout();
        w = math.max(w, tp.width);
      }
      out[c] = (w + 26).clamp(_kMinCol, _kMaxCol).toDouble();
    }
    tp.dispose();
    return out;
  }

  /// Brings the source cell on screen. The pinned header and row-number
  /// column are subtracted from the viewport so a cell never ends up hidden
  /// behind them.
  void _reveal(int row, int col) {
    final widths = _widths;
    if (_data == null || widths == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_v.hasClients && row >= _firstDataRow) {
        final p = _v.position;
        final y = (row - _firstDataRow) * _kRowH;
        final view = p.viewportDimension - _kHeadH;
        var target = p.pixels;
        if (y < p.pixels) {
          target = y;
        } else if (y + _kRowH > p.pixels + view) {
          target = y + _kRowH - view;
        }
        if (target != p.pixels) {
          _v.jumpTo(target.clamp(p.minScrollExtent, p.maxScrollExtent));
        }
      }
      if (_h.hasClients && col < widths.length) {
        final p = _h.position;
        var x = 0.0;
        for (var i = 0; i < col; i++) {
          x += widths[i];
        }
        final view = p.viewportDimension - _numW;
        var target = p.pixels;
        if (x < p.pixels) {
          target = x;
        } else if (x + widths[col] > p.pixels + view) {
          target = x + widths[col] - view;
        }
        if (target != p.pixels) {
          _h.jumpTo(target.clamp(p.minScrollExtent, p.maxScrollExtent));
        }
      }
    });
  }

  // ----------------------------------------------------------------- editing

  void _select(int row, int col) {
    final already = _sel?.row == row && _sel?.col == col;
    if (_editCell != null) _commitEdit();
    setState(() => _sel = (row: row, col: col));
    if (already && _ctl.editing) _beginEdit(row, col);
    _focus.requestFocus();
  }

  void _beginEdit(int row, int col) {
    final d = _data!;
    _editText?.dispose();
    _editFocus?.removeListener(_onEditFocus);
    _editFocus?.dispose();
    _editText = TextEditingController(text: d.rows[row][col]);
    _editText!.selection =
        TextSelection(baseOffset: 0, extentOffset: _editText!.text.length);
    _editFocus = FocusNode(debugLabel: 'sheet-cell')..addListener(_onEditFocus);
    setState(() => _editCell = (row: row, col: col));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editFocus?.requestFocus();
    });
  }

  void _onEditFocus() {
    final f = _editFocus;
    if (f != null && !f.hasFocus && _editCell != null) _commitEdit();
  }

  void _commitEdit() {
    final cell = _editCell;
    final text = _editText;
    if (cell == null || text == null) return;
    final d = _data!;
    _editCell = null;
    if (cell.row < d.rows.length && d.rows[cell.row][cell.col] != text.text) {
      d.rows[cell.row][cell.col] = text.text;
      _ctl.markDirty();
    }
    if (mounted) setState(() {});
  }

  void _commitAndMove(int dRow, int dCol) {
    final cell = _editCell;
    _commitEdit();
    if (cell == null) return;
    _move(cell.row, cell.col, dRow, dCol);
  }

  void _move(int row, int col, int dRow, int dCol) {
    final d = _data!;
    final r = (row + dRow).clamp(0, d.rows.length - 1);
    final c = (col + dCol).clamp(0, d.columns - 1);
    setState(() => _sel = (row: r, col: c));
    _reveal(r, c);
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final s = _sel;
    if (_editCell != null || s == null) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      _move(s.row, s.col, 1, 0);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _move(s.row, s.col, -1, 0);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _move(s.row, s.col, 0, -1);
    } else if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.tab) {
      _move(s.row, s.col, 0, 1);
    } else if (k == LogicalKeyboardKey.enter && _ctl.editing) {
      _beginEdit(s.row, s.col);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _addRow() {
    final d = _data!;
    _commitEdit();
    d.rows.add(List<String>.filled(d.columns, ''));
    _ctl.markDirty();
    final row = d.rows.length - 1;
    setState(() => _sel = (row: row, col: 0));
    // The new row exists after this frame's layout; reveal then.
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(row, 0));
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    if (_error != null) {
      return EmptyState(
        icon: CupertinoIcons.exclamationmark_triangle,
        title: l10n.fileViewerSheetEmpty,
      );
    }
    final d = _data;
    if (d == null) {
      return const Center(child: AppSpinner());
    }
    if (d.rows.isEmpty || d.columns == 0) {
      return EmptyState(
        icon: CupertinoIcons.table,
        title: l10n.fileViewerSheetEmpty,
      );
    }
    _widths ??= _measure(theme);
    final widths = _widths!;
    final numW = _numW;
    final editing = _ctl.editing;

    final status =
        '${l10n.fileViewerSheetRows(_dataRows)} · ${l10n.fileViewerSheetColumns(d.columns)}';
    if (status != _lastStatus) {
      _lastStatus = status;
      _ctl.status = status;
    }

    final body = ColoredBox(
      color: theme.surface,
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        child: TableView.builder(
          verticalDetails: ScrollableDetails.vertical(controller: _v),
          horizontalDetails: ScrollableDetails.horizontal(controller: _h),
          diagonalDragBehavior: DiagonalDragBehavior.free,
          pinnedRowCount: 1,
          pinnedColumnCount: 1,
          rowCount: 1 + _dataRows,
          columnCount: 1 + d.columns,
          columnBuilder: (c) => TableSpan(
            extent: FixedTableSpanExtent(c == 0 ? numW : widths[c - 1]),
            foregroundDecoration: TableSpanDecoration(
              border: TableSpanBorder(
                trailing: BorderSide(color: theme.divider, width: 0.5),
              ),
            ),
          ),
          rowBuilder: (r) => TableSpan(
            extent: FixedTableSpanExtent(r == 0 ? _kHeadH : _kRowH),
            backgroundDecoration: TableSpanDecoration(
              color: r == 0
                  ? theme.surfaceRaised
                  : (r.isOdd
                      ? null
                      : theme.surfaceSunken
                          .withValues(alpha: theme.isLight ? 0.6 : 0.55)),
              border: TableSpanBorder(
                trailing: BorderSide(
                  color: theme.divider,
                  width: r == 0 ? 1 : 0.5,
                ),
              ),
            ),
          ),
          cellBuilder: (context, v) => _buildCell(theme, d, widths, v),
        ),
      ),
    );

    final sel = _sel;
    String? detail;
    String? detailRef;
    String? full;
    if (sel != null && sel.row < d.rows.length && _editCell == null) {
      final v = d.rows[sel.row][sel.col];
      if (v.contains('\n') || v.length * 7.0 > widths[sel.col] - 20) {
        full = v;
        detail = v.length > 2000 ? '${v.substring(0, 2000)}…' : v;
        detailRef = '${columnLetters(sel.col)}${sel.row + 1}';
      }
    }

    return Column(
      children: [
        Expanded(child: body),
        if (detail != null)
          _DetailStrip(
            theme: theme,
            reference: detailRef!,
            value: detail,
            onCopy: () => copyText(
              context,
              full!,
              toast: l10n.fileViewerJsonCopied,
              haptic: CopyHaptic.light,
            ),
          ),
        if (editing)
          Container(
            decoration: BoxDecoration(
              color: theme.surfaceRaised,
              border: Border(top: BorderSide(color: theme.divider, width: 0.5)),
            ),
            padding:
                EdgeInsets.fromLTRB(12, 8, 12, edgeToEdgeBottom(context, 8)),
            alignment: Alignment.centerLeft,
            child: SheetActionButton(
              label: l10n.fileViewerSheetAddRow,
              icon: CupertinoIcons.plus,
              tonal: true,
              expand: false,
              minHeight: 44,
              onTap: _addRow,
            ),
          )
        else
          SizedBox(height: edgeToEdgeBottom(context, 0)),
      ],
    );
  }

  TableViewCell _buildCell(
      AppTheme theme, SheetData d, List<double> widths, TableVicinity v) {
    final t = v.row, c = v.column;
    final rowStyle = theme.caption.copyWith(
      color: theme.inkMuted,
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (c == 0) {
      if (t == 0) {
        return TableViewCell(child: ColoredBox(color: theme.surfaceRaised));
      }
      final src = t - 1 + _firstDataRow;
      return TableViewCell(
        child: ColoredBox(
          color: theme.surfaceRaised,
          child: Center(child: Text('${src + 1}', style: rowStyle)),
        ),
      );
    }
    final col = c - 1;
    if (t == 0) {
      if (_header) {
        return TableViewCell(child: _cellBody(theme, d, 0, col, head: true));
      }
      return TableViewCell(
        child: Center(
          child: Text(columnLetters(col),
              style:
                  rowStyle.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      );
    }
    final src = t - 1 + _firstDataRow;
    return TableViewCell(child: _cellBody(theme, d, src, col));
  }

  Widget _cellBody(AppTheme theme, SheetData d, int src, int col,
      {bool head = false}) {
    final selected = _sel?.row == src && _sel?.col == col;
    final editingThis = _editCell?.row == src && _editCell?.col == col;
    final key = src * d.columns + col;
    final isMatch = _matches.contains(key);
    final isCurrent = _currentKey == key;
    final numeric = !head && d.numericColumns[col];
    var value = d.rows[src][col];
    if (value.contains('\n')) {
      value = value.replaceAll(RegExp(r'\s*\n\s*'), ' ⏎ ');
    }

    final style = (head ? theme.bodyEmph : theme.body).copyWith(
      fontSize: 13.5,
      color: theme.ink,
      fontFeatures: numeric ? const [FontFeature.tabularFigures()] : null,
    );

    final Widget child;
    if (editingThis) {
      child = _CellEditor(
        theme: theme,
        controller: _editText!,
        focusNode: _editFocus!,
        style: style,
        numeric: numeric,
        onEnter: () => _commitAndMove(1, 0),
        onTab: () => _commitAndMove(0, 1),
        onEscape: () {
          _editText!.text = d.rows[src][col];
          _commitEdit();
          _focus.requestFocus();
        },
      );
    } else {
      child = Align(
        alignment: numeric ? Alignment.centerRight : Alignment.centerLeft,
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          style: style,
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: editingThis ? null : () => _select(src, col),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: selected ? Border.all(color: theme.accent, width: 2) : null,
        ),
        child: ColoredBox(
          color: isCurrent
              ? theme.accent.withValues(alpha: 0.38)
              : isMatch
                  ? theme.accentSoft
                  : const Color(0x00000000),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: child,
          ),
        ),
      ),
    );
  }

  /// Find reports matches and the current one; the grid repaints highlights.
  void _setMatches(Set<int> m, int? current) {
    if (!mounted) return;
    setState(() {
      _matches = m;
      _currentKey = current;
    });
    if (current != null && _data != null) {
      _reveal(current ~/ _data!.columns, current % _data!.columns);
    }
  }
}

/// The value of a long or multi-line selected cell, in full. Tap copies it.
class _DetailStrip extends StatelessWidget {
  const _DetailStrip({
    required this.theme,
    required this.reference,
    required this.value,
    required this.onCopy,
  });

  final AppTheme theme;
  final String reference;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return FocusableTap(
      onTap: onCopy,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 132),
        width: double.infinity,
        decoration: BoxDecoration(
          color: theme.surfaceRaised,
          border: Border(top: BorderSide(color: theme.divider, width: 0.5)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(reference,
                style: theme.monoTiny
                    .copyWith(color: theme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                child: Text(value,
                    style:
                        theme.body.copyWith(fontSize: 13.5, color: theme.ink)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bare [EditableText] styled by tokens: a framed text field would fight
/// the cell's own grid lines. Enter and Tab are surfaced to the grid, which
/// owns "where does focus go next".
class _CellEditor extends StatelessWidget {
  const _CellEditor({
    required this.theme,
    required this.controller,
    required this.focusNode,
    required this.style,
    required this.numeric,
    required this.onEnter,
    required this.onTab,
    required this.onEscape,
  });

  final AppTheme theme;
  final TextEditingController controller;
  final FocusNode focusNode;
  final TextStyle style;
  final bool numeric;
  final VoidCallback onEnter;
  final VoidCallback onTab;
  final VoidCallback onEscape;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.tab) {
          onTab();
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.escape) {
          onEscape();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Center(
        child: EditableText(
          controller: controller,
          focusNode: focusNode,
          style: style,
          cursorColor: theme.accent,
          backgroundCursorColor: theme.inkMuted,
          selectionColor: theme.accent.withValues(alpha: 0.3),
          textAlign: numeric ? TextAlign.right : TextAlign.left,
          maxLines: 1,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => onEnter(),
        ),
      ),
    );
  }
}

/// Find over every cell. Scans in slices of rows with a yield between them so
/// typing in the find bar stays live on a 100k-row sheet; a newer query
/// cancels the run in flight.
class _SheetFind implements ViewerFind {
  _SheetFind(this._s);

  final _SheetBodyState _s;
  final ValueNotifier<FindStatus> _status = ValueNotifier(FindStatus.none);
  List<int> _hits = const [];
  int _index = -1;
  int _token = 0;
  String _query = '';

  @override
  ValueListenable<FindStatus> get status => _status;

  void rerun() {
    if (_query.isNotEmpty) search(_query);
  }

  @override
  void search(String query) {
    _query = query;
    final token = ++_token;
    final d = _s._data;
    if (query.isEmpty || d == null) {
      _publish(const [], -1);
      return;
    }
    _scan(token, d, query.toLowerCase());
  }

  Future<void> _scan(int token, SheetData d, String q) async {
    final hits = <int>[];
    _status.value = const FindStatus(busy: true);
    const slice = 4000;
    for (var start = 0; start < d.rows.length; start += slice) {
      final end = math.min(start + slice, d.rows.length);
      for (var r = start; r < end; r++) {
        final row = d.rows[r];
        for (var c = 0; c < row.length; c++) {
          final v = row[c];
          if (v.length >= q.length && v.toLowerCase().contains(q)) {
            hits.add(r * d.columns + c);
          }
        }
      }
      await Future<void>.delayed(Duration.zero);
      if (token != _token) return;
    }
    // Start from the match at or after the selection, like a text editor.
    var idx = 0;
    final sel = _s._sel;
    if (sel != null) {
      final from = sel.row * d.columns + sel.col;
      final i = hits.indexWhere((k) => k >= from);
      idx = i < 0 ? 0 : i;
    }
    _publish(hits, hits.isEmpty ? -1 : idx);
  }

  void _publish(List<int> hits, int index) {
    _hits = hits;
    _index = index;
    _status.value =
        FindStatus(total: hits.length, current: index < 0 ? 0 : index + 1);
    _s._setMatches(hits.toSet(), index < 0 ? null : hits[index]);
  }

  @override
  void next() => _step(1);

  @override
  void previous() => _step(-1);

  void _step(int by) {
    if (_hits.isEmpty) return;
    _index = (_index + by) % _hits.length;
    if (_index < 0) _index += _hits.length;
    _status.value = FindStatus(total: _hits.length, current: _index + 1);
    _s._setMatches(_s._matches, _hits[_index]);
  }

  @override
  void clear() {
    _query = '';
    _token++;
    _hits = const [];
    _index = -1;
    _status.value = FindStatus.none;
    _s._setMatches(const {}, null);
  }

  void dispose() {
    _token++;
    _status.dispose();
  }
}
