
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show SelectionArea;
import 'package:flutter/widgets.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../services/clipboard_actions.dart';
import '../../theme/app_theme.dart';
import '../../theme/layout.dart';
import '../../theme/theme_preference.dart' show AppThemeBrightness;
import '../../theme/theme_scope.dart';
import '../../ui/foundation/caps.dart';
import '../../widgets/app_spinner.dart';
import '../../widgets/segmented_control.dart';
import '../../widgets/sheet_kit.dart';
import '../viewer_controller.dart';
import 'json_model.dart';

enum _JsonMode { tree, source }

/// A JSON document as a collapsible tree (default) or pretty-printed source.
///
/// The tree is flattened to the rows that are currently visible and drawn by
/// a fixed-extent `ListView.builder`, so a 10 MB file with 100k nodes scrolls
/// like a short one and "scroll to match" is `index * rowHeight`. Containers
/// materialise their children only when first opened.
class JsonBody extends StatefulWidget {
  const JsonBody({super.key, required this.ctx});

  final ViewerBodyContext ctx;

  @override
  State<JsonBody> createState() => _JsonBodyState();
}

class _JsonBodyState extends State<JsonBody> {
  JsonParseResult? _result;
  _JsonMode _mode = _JsonMode.tree;
  bool _configured = false;

  JsonNode? _root;
  List<JsonNode> _visible = const [];
  List<String> _lines = const [];

  final ScrollController _scroll = ScrollController();
  late final _JsonFind _find = _JsonFind(this);

  // Find state, per mode.
  List<JsonNode> _nodeMatches = const [];
  Set<int> _lineMatches = const {};
  int _current = -1;
  String _query = '';

  ViewerController get _ctl => widget.ctx.controller;

  double get _rowH => Caps.touchFirst ? 38 : 28;
  static const double _lineH = 20;

  @override
  void initState() {
    super.initState();
    parseJsonAsync(widget.ctx.bytes, widget.ctx.fileName).then((r) {
      if (!mounted) return;
      setState(() {
        _result = r;
        _lines = (r.pretty ?? r.text).split('\n');
        if (r.ok) {
          _root = JsonNode(r.value, null, null, 0);
          _expandTo(_root!, 2);
          _reflatten();
        } else {
          _mode = _JsonMode.source;
        }
      });
      _configure();
    }).catchError((Object e) {
      if (!mounted) return;
      setState(() {
        _result = JsonParseResult(text: '', message: '$e');
        _mode = _JsonMode.source;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_configured) {
      _configured = true;
      _configure();
    }
  }

  void _configure() {
    if (!_configured || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final ok = _result?.ok ?? false;
    _ctl.configure(
      find: _find,
      actions: ok
          ? [
              ViewerMenuAction(
                label: l10n.fileViewerJsonExpandAll,
                icon: CupertinoIcons.arrow_up_left_arrow_down_right,
                onSelected: () => _setAll(true),
              ),
              ViewerMenuAction(
                label: l10n.fileViewerJsonCollapseAll,
                icon: CupertinoIcons.arrow_down_right_arrow_up_left,
                onSelected: () => _setAll(false),
              ),
            ]
          : const [],
    );
  }

  /// Root open to [depth] levels (root is level 0, so 2 shows the root's
  /// children and their children).
  void _expandTo(JsonNode n, int depth) {
    if (!n.isContainer || n.depth >= depth) return;
    n.expanded = true;
    for (final c in n.children) {
      _expandTo(c, depth);
    }
  }

  void _reflatten() {
    final out = <JsonNode>[];
    _root?.flattenVisible(out);
    _visible = out;
  }

  void _setAll(bool open) {
    final root = _root;
    if (root == null) return;
    setState(() {
      root.setExpandedDeep(open);
      // A collapsed root would be an empty page: keep it open.
      root.expanded = true;
      _reflatten();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _toggle(JsonNode n) {
    setState(() {
      n.expanded = !n.expanded;
      _reflatten();
    });
  }

  @override
  void dispose() {
    _find.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _setMode(_JsonMode m) {
    if (m == _mode) return;
    setState(() => _mode = m);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (_query.isNotEmpty) _find.search(_query);
  }

  Future<void> _menu(JsonNode n) async {
    final l10n = AppLocalizations.of(context);
    final pick = await showIosActionSheet<int>(
      context,
      title: n.path,
      actions: [
        IosSheetAction(
          label: l10n.fileViewerJsonCopyValue,
          value: 0,
          icon: CupertinoIcons.doc_on_doc,
        ),
        IosSheetAction(
          label: l10n.fileViewerJsonCopyPath,
          value: 1,
          icon: CupertinoIcons.arrow_branch,
        ),
      ],
    );
    if (!mounted || pick == null) return;
    await copyText(
      context,
      pick == 0 ? n.copyText : n.path,
      toast: l10n.fileViewerJsonCopied,
      haptic: CopyHaptic.light,
    );
  }

  // Find ----------------------------------------------------------------

  void _applyMatches(
      {List<JsonNode> nodes = const [], Set<int> lines = const {}, int current = -1}) {
    if (!mounted) return;
    setState(() {
      _nodeMatches = nodes;
      _lineMatches = lines;
      _current = current;
    });
  }

  /// Opens every ancestor of [n] and scrolls it to the middle of the view.
  void _revealNode(JsonNode n) {
    setState(() {
      for (var p = n.parent; p != null; p = p.parent) {
        p.expanded = true;
      }
      _reflatten();
    });
    final i = _visible.indexOf(n);
    if (i >= 0) _scrollToIndex(i, _rowH);
  }

  void _scrollToIndex(int i, double h) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final p = _scroll.position;
      final target = i * h - (p.viewportDimension - h) / 2;
      _scroll.jumpTo(target.clamp(0.0, p.maxScrollExtent));
    });
  }

  // Build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final r = _result;
    if (r == null) return const Center(child: AppSpinner());
    final bottom = edgeToEdgeBottom(context, 24);

    Widget content;
    if (!r.ok) {
      content = Column(
        children: [
          _ErrorHeader(theme: theme, result: r),
          Expanded(child: _source(theme, bottom, errorLine: r.line - 1)),
        ],
      );
    } else {
      content = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: IosSegmentedControl<_JsonMode>(
              segments: [
                IosSegment(value: _JsonMode.tree, label: l10n.fileViewerJsonTree),
                IosSegment(value: _JsonMode.source, label: l10n.fileViewerJsonSource),
              ],
              value: _mode,
              onChanged: _setMode,
            ),
          ),
          Expanded(
            child: _mode == _JsonMode.tree
                ? _tree(theme, bottom)
                : _source(theme, bottom),
          ),
        ],
      );
    }
    return ColoredBox(color: theme.surface, child: content);
  }

  Widget _tree(AppTheme theme, double bottom) {
    final palette = _JsonPalette.of(theme);
    final current = _current >= 0 && _current < _nodeMatches.length
        ? _nodeMatches[_current]
        : null;
    return ListView.builder(
      controller: _scroll,
      itemExtent: _rowH,
      itemCount: _visible.length,
      padding: EdgeInsets.only(bottom: bottom),
      itemBuilder: (context, i) {
        final n = _visible[i];
        return _NodeRow(
          node: n,
          theme: theme,
          palette: palette,
          height: _rowH,
          current: identical(n, current),
          onToggle: () => _toggle(n),
          onMenu: () => _menu(n),
        );
      },
    );
  }

  Widget _source(AppTheme theme, double bottom, {int? errorLine}) {
    final gutter = '${_lines.length}'.length * 8.0 + 20;
    final mono = theme.mono.copyWith(fontSize: 12.5, height: 1.0, color: theme.ink);
    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        itemExtent: _lineH,
        itemCount: _lines.length,
        padding: EdgeInsets.only(bottom: bottom),
        itemBuilder: (context, i) {
          final hit = _lineMatches.contains(i);
          final cur = hit && _current >= 0 && _lineMatchList[_current] == i;
          final bad = errorLine == i;
          return ColoredBox(
            color: bad
                ? theme.danger.withValues(alpha: 0.16)
                : cur
                    ? theme.accent.withValues(alpha: 0.32)
                    : hit
                        ? theme.accentSoft
                        : const Color(0x00000000),
            child: Row(
              children: [
                SizedBox(
                  width: gutter,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text('${i + 1}',
                        textAlign: TextAlign.right,
                        style: mono.copyWith(color: theme.inkMuted, fontSize: 11)),
                  ),
                ),
                Expanded(
                  child: Text(_lines[i],
                      maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: mono),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<int> get _lineMatchList => _lineMatches.toList()..sort();
}

/// Content colours for scalar kinds, picked per brightness: the accent is a
/// brand colour and cannot also be the string green.
class _JsonPalette {
  const _JsonPalette({
    required this.string,
    required this.number,
    required this.literal,
    required this.muted,
    required this.key,
  });

  final Color string;
  final Color number;
  final Color literal;
  final Color muted;
  final Color key;

  factory _JsonPalette.of(AppTheme theme) => _JsonPalette(
        string: theme.isLight ? const Color(0xFF1F7A45) : const Color(0xFF7FD6A0),
        number: theme.accent,
        literal: theme.isLight ? const Color(0xFF8250C4) : const Color(0xFFB99BF0),
        muted: theme.inkMuted,
        key: theme.ink,
      );
}

class _NodeRow extends StatelessWidget {
  const _NodeRow({
    required this.node,
    required this.theme,
    required this.palette,
    required this.height,
    required this.current,
    required this.onToggle,
    required this.onMenu,
  });

  final JsonNode node;
  final AppTheme theme;
  final _JsonPalette palette;
  final double height;
  final bool current;
  final VoidCallback onToggle;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final n = node;
    final base = theme.mono.copyWith(fontSize: 13, height: 1.0);
    final spans = <InlineSpan>[];
    final k = n.key;
    if (k != null) {
      spans.add(TextSpan(
        text: k is int ? '$k' : '$k',
        style: base.copyWith(
            color: k is int ? palette.muted : palette.key,
            fontWeight: k is int ? FontWeight.w400 : FontWeight.w600),
      ));
      spans.add(TextSpan(text: ': ', style: base.copyWith(color: palette.muted)));
    }
    final v = n.value;
    if (v is Map) {
      spans.add(TextSpan(text: '{${n.count}}', style: base.copyWith(color: palette.muted)));
    } else if (v is List) {
      spans.add(TextSpan(text: '[${n.count}]', style: base.copyWith(color: palette.muted)));
    } else if (v is String) {
      final shown = v.length > 400 ? '${v.substring(0, 400)}…' : v;
      spans.add(TextSpan(
          text: '"${shown.replaceAll('\n', r'\n')}"',
          style: base.copyWith(color: palette.string)));
    } else if (v is num) {
      spans.add(TextSpan(text: '$v', style: base.copyWith(color: palette.number)));
    } else {
      spans.add(TextSpan(text: '$v', style: base.copyWith(color: palette.literal)));
    }

    final row = Container(
      height: height,
      color: current
          ? theme.accent.withValues(alpha: 0.3)
          : n.matched
              ? theme.accentSoft
              : null,
      padding: EdgeInsets.only(left: 10 + n.depth * 16.0, right: 12),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            child: n.isContainer
                ? Icon(
                    n.expanded
                        ? CupertinoIcons.chevron_down
                        : CupertinoIcons.chevron_right,
                    size: 12,
                    color: theme.inkMuted,
                  )
                : null,
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Text.rich(
              TextSpan(children: spans),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: n.isContainer ? onToggle : null,
      onLongPress: onMenu,
      onSecondaryTap: onMenu,
      child: row,
    );
  }
}

class _ErrorHeader extends StatelessWidget {
  const _ErrorHeader({required this.theme, required this.result});

  final AppTheme theme;
  final JsonParseResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.danger.withValues(alpha: 0.10),
        border: Border(bottom: BorderSide(color: theme.divider, width: 0.5)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(CupertinoIcons.exclamationmark_triangle_fill,
              size: 20, color: theme.danger),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.fileViewerJsonInvalid,
                    style: theme.bodyEmph.copyWith(color: theme.ink)),
                const SizedBox(height: 2),
                Text(
                  l10n.fileViewerJsonInvalidAt(
                      result.message ?? '', result.line, result.column),
                  style: theme.caption.copyWith(color: theme.inkSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Find over keys and values (tree) or lines (source). Cheap enough to run
/// synchronously: it is one pass of `contains` over at most a few hundred
/// thousand strings, and the shell debounces keystrokes.
class _JsonFind implements ViewerFind {
  _JsonFind(this._s);

  final _JsonBodyState _s;
  final ValueNotifier<FindStatus> _status = ValueNotifier(FindStatus.none);
  int _total = 0;
  int _index = -1;

  @override
  ValueListenable<FindStatus> get status => _status;

  void _clearMarks() {
    for (final n in _s._nodeMatches) {
      n.matched = false;
    }
  }

  @override
  void search(String query) {
    _s._query = query;
    _clearMarks();
    final q = query.toLowerCase();
    if (q.isEmpty) {
      _publish(0, -1);
      _s._applyMatches();
      return;
    }
    if (_s._mode == _JsonMode.source || _s._root == null) {
      final lines = <int>{};
      for (var i = 0; i < _s._lines.length; i++) {
        if (_s._lines[i].toLowerCase().contains(q)) lines.add(i);
      }
      final sorted = lines.toList()..sort();
      _publish(sorted.length, sorted.isEmpty ? -1 : 0);
      _s._applyMatches(lines: lines, current: sorted.isEmpty ? -1 : 0);
      if (sorted.isNotEmpty) _s._scrollToIndex(sorted.first, _JsonBodyState._lineH);
      return;
    }
    final hits = <JsonNode>[];
    void walk(JsonNode n) {
      final k = n.key;
      var hit = k is String && k.toLowerCase().contains(q);
      if (!hit && !n.isContainer) {
        final v = n.value;
        hit = v != null && '$v'.toLowerCase().contains(q) ||
            (v == null && 'null'.contains(q));
      }
      if (hit) {
        n.matched = true;
        hits.add(n);
      }
      if (n.isContainer) {
        for (final c in n.children) {
          walk(c);
        }
      }
    }

    walk(_s._root!);
    _publish(hits.length, hits.isEmpty ? -1 : 0);
    _s._applyMatches(nodes: hits, current: hits.isEmpty ? -1 : 0);
    if (hits.isNotEmpty) _s._revealNode(hits.first);
  }

  void _publish(int total, int index) {
    _total = total;
    _index = index;
    _status.value = FindStatus(total: total, current: index < 0 ? 0 : index + 1);
  }

  void _step(int by) {
    if (_total == 0) return;
    _index = (_index + by) % _total;
    if (_index < 0) _index += _total;
    _status.value = FindStatus(total: _total, current: _index + 1);
    if (_s._mode == _JsonMode.source || _s._root == null) {
      _s._applyMatches(lines: _s._lineMatches, current: _index);
      _s._scrollToIndex(_s._lineMatchList[_index], _JsonBodyState._lineH);
    } else {
      _s._applyMatches(nodes: _s._nodeMatches, current: _index);
      _s._revealNode(_s._nodeMatches[_index]);
    }
  }

  @override
  void next() => _step(1);

  @override
  void previous() => _step(-1);

  @override
  void clear() => search('');

  void dispose() {
    _clearMarks();
    _status.dispose();
  }
}

