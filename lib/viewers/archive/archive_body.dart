import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../l10n/generated/app_localizations.dart';
import '../../keyboard/focusable_tap.dart';
import '../../media/file_meta.dart';
import '../../theme/app_theme.dart';
import '../../theme/layout.dart';
import '../../theme/theme_scope.dart';
import '../../widgets/app_spinner.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/spring_press.dart';
import '../file_type_tile.dart';
import '../viewer_controller.dart';
import '../viewer_source.dart';
import 'archive_model.dart';

/// A zip / tar / gzip listing with folder navigation. Tapping a file inflates
/// that one entry (in an isolate, with size and ratio guards) and opens it in
/// a viewer pushed on top; the archive itself is never unpacked to disk.
class ArchiveBody extends StatefulWidget {
  const ArchiveBody({super.key, required this.ctx});

  final ViewerBodyContext ctx;

  @override
  State<ArchiveBody> createState() => _ArchiveBodyState();
}

class _ArchiveBodyState extends State<ArchiveBody> {
  ArchiveListing? _listing;
  ArchiveDir _root = ArchiveDir('');
  List<ArchiveEntryInfo> _files = const [];
  List<String> _cwd = const [];
  String _query = '';
  String? _busy;
  bool _configured = false;
  String? _lastStatus;

  final ScrollController _crumbScroll = ScrollController();
  late final _ArchiveFind _find = _ArchiveFind(this);

  ViewerController get _ctl => widget.ctx.controller;

  @override
  void initState() {
    super.initState();
    listArchiveAsync(widget.ctx.bytes, widget.ctx.fileName).then((l) {
      if (!mounted) return;
      setState(() {
        _listing = l;
        _root = buildArchiveTree(l.entries);
        _files = [for (final e in l.entries) if (!e.isDir) e];
      });
    }).catchError((Object _) {
      if (!mounted) return;
      setState(() =>
          _listing = const ArchiveListing(format: ArchiveFormat.unknown, failed: true));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_configured) {
      _configured = true;
      _ctl.configure(find: _find);
    }
  }

  @override
  void dispose() {
    _find.dispose();
    _crumbScroll.dispose();
    super.dispose();
  }

  void _go(List<String> cwd) {
    setState(() => _cwd = cwd);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_crumbScroll.hasClients) {
        _crumbScroll.jumpTo(_crumbScroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _open(ArchiveEntryInfo e) async {
    if (_busy != null) return;
    final l10n = AppLocalizations.of(context);
    final toast = AppToast.of(context);
    if (e.encrypted) {
      toast.show(l10n.fileViewerArchiveEncrypted,
          tone: ToastTone.danger, icon: CupertinoIcons.lock_fill);
      return;
    }
    setState(() => _busy = e.path);
    ArchiveExtractResult res;
    try {
      res = await extractEntryAsync(widget.ctx.bytes, widget.ctx.fileName, e.path);
    } catch (_) {
      res = const ArchiveExtractResult(error: ArchiveExtractError.failed);
    }
    if (!mounted) return;
    setState(() => _busy = null);
    final bytes = res.bytes;
    if (bytes != null) {
      _ctl.openNested(ViewerSource.memory(bytes, fileName: e.name));
      return;
    }
    final msg = switch (res.error) {
      ArchiveExtractError.encrypted => l10n.fileViewerArchiveEncrypted,
      ArchiveExtractError.tooBig => l10n.fileViewerArchiveTooBig,
      ArchiveExtractError.bomb => l10n.fileViewerArchiveBomb,
      _ => l10n.fileViewerArchiveOpenFailed,
    };
    toast.show(msg, tone: ToastTone.danger);
  }

  void _setQuery(String q) {
    setState(() => _query = q.trim());
  }

  List<ArchiveEntryInfo> get _matches {
    final q = _query.toLowerCase();
    return [for (final e in _files) if (e.name.toLowerCase().contains(q)) e];
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final listing = _listing;
    if (listing == null) return const Center(child: AppSpinner());
    if (listing.failed) {
      return EmptyState(
        icon: CupertinoIcons.exclamationmark_triangle,
        title: l10n.fileViewerArchiveCorrupt,
      );
    }
    if (_files.isEmpty && _root.itemCount == 0) {
      return EmptyState(
        icon: CupertinoIcons.archivebox,
        title: l10n.fileViewerArchiveEmpty,
      );
    }

    var total = 0;
    for (final f in _files) {
      total += f.size;
    }
    final status = total > 0
        ? '${l10n.fileViewerArchiveFiles(_files.length)} · ${formatFileSize(total)}'
        : l10n.fileViewerArchiveFiles(_files.length);
    if (status != _lastStatus) {
      _lastStatus = status;
      _ctl.status = status;
    }

    final bottom = edgeToEdgeBottom(context, 24);
    final searching = _query.isNotEmpty;
    final locale = l10n.localeName;
    final rows = <_RowData>[];
    if (searching) {
      for (final e in _matches) {
        rows.add(_RowData.file(e));
      }
    } else {
      final dir = _root.dirAt(_cwd) ?? _root;
      final names = dir.dirs.keys.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      for (final n in names) {
        rows.add(_RowData.dir(n, dir.dirs[n]!));
      }
      final files = [...dir.files]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      for (final f in files) {
        rows.add(_RowData.file(f));
      }
    }

    return ColoredBox(
      color: theme.surface,
      child: Column(
        children: [
          if (!searching && _cwd.isNotEmpty || !searching && _root.dirs.isNotEmpty)
            _Crumbs(
              theme: theme,
              root: l10n.fileViewerArchiveRoot,
              parts: _cwd,
              controller: _crumbScroll,
              onGo: _go,
            ),
          Expanded(
            child: rows.isEmpty
                ? EmptyState(
                    icon: CupertinoIcons.search,
                    title: l10n.fileViewerArchiveNoMatch,
                    compact: true,
                  )
                : ListView.builder(
                    padding: EdgeInsets.only(bottom: bottom),
                    itemCount: rows.length,
                    itemExtent: 60,
                    itemBuilder: (context, i) {
                      final r = rows[i];
                      if (r.dir != null) {
                        return _EntryRow(
                          theme: theme,
                          leading: _FolderTile(theme: theme),
                          title: r.name,
                          subtitle: l10n.fileViewerArchiveItems(r.dir!.itemCount),
                          trailing: Icon(CupertinoIcons.chevron_right,
                              size: 14, color: theme.inkMuted),
                          onTap: () => _go([..._cwd, r.name]),
                        );
                      }
                      final e = r.file!;
                      return _EntryRow(
                        theme: theme,
                        leading: FileTypeTile(fileName: e.name, size: 36),
                        title: e.name,
                        subtitle: searching ? _parentOf(e.path) : _meta(e, locale),
                        trailing: _busy == e.path
                            ? const AppSpinner()
                            : e.encrypted
                                ? Icon(CupertinoIcons.lock_fill,
                                    size: 16, color: theme.inkMuted)
                                : null,
                        onTap: () => _open(e),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _parentOf(String path) =>
      path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : '/';

  String _meta(ArchiveEntryInfo e, String locale) {
    final parts = <String>[
      if (e.size > 0) formatFileSize(e.size),
      if (e.modified != null) DateFormat.yMMMd(locale).format(e.modified!),
    ];
    return parts.join(' · ');
  }
}

class _RowData {
  _RowData.dir(this.name, ArchiveDir this.dir) : file = null;
  _RowData.file(ArchiveEntryInfo this.file)
      : name = file.name,
        dir = null;
  final String name;
  final ArchiveDir? dir;
  final ArchiveEntryInfo? file;
}

/// A folder's type tile: the same 36pt rounded square as a file's, with a
/// folder glyph in the accent.
class _FolderTile extends StatelessWidget {
  const _FolderTile({required this.theme});

  final AppTheme theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(theme.radiusSm),
        border: Border.all(color: theme.accent.withValues(alpha: 0.22), width: 0.8),
      ),
      child: Icon(CupertinoIcons.folder_fill, size: 19, color: theme.accent),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.theme,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final AppTheme theme;
  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SpringPress(
      onTap: onTap,
      scale: 0.99,
      haptic: false,
      semanticLabel: title,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: theme.divider, width: 0.5),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.bodyEmph.copyWith(color: theme.ink)),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.caption.copyWith(color: theme.inkMuted)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// The path bar: Archive › folder › folder. Each crumb jumps back to it.
class _Crumbs extends StatelessWidget {
  const _Crumbs({
    required this.theme,
    required this.root,
    required this.parts,
    required this.controller,
    required this.onGo,
  });

  final AppTheme theme;
  final String root;
  final List<String> parts;
  final ScrollController controller;
  final ValueChanged<List<String>> onGo;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    Widget crumb(String label, List<String> to, bool last) => FocusableTap(
          onTap: last ? null : () => onGo(to),
          semanticLabel: label,
          radius: 8,
          hover: HoverEffect.tint,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Text(
              label,
              maxLines: 1,
              style: theme.bodyEmph.copyWith(
                fontSize: 14,
                color: last ? theme.ink : theme.accent,
              ),
            ),
          ),
        );
    items.add(crumb(root, const [], parts.isEmpty));
    for (var i = 0; i < parts.length; i++) {
      items.add(Icon(CupertinoIcons.chevron_right, size: 11, color: theme.inkMuted));
      items.add(crumb(parts[i], parts.sublist(0, i + 1), i == parts.length - 1));
    }
    return Container(
      height: 44,
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.surfaceRaised,
        border: Border(bottom: BorderSide(color: theme.divider, width: 0.5)),
      ),
      child: SingleChildScrollView(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: items),
      ),
    );
  }
}

/// Find as a filter: while a query is active the list is the flat set of
/// files, across every folder, whose name contains it. There is no "next":
/// the matches are the list.
class _ArchiveFind implements ViewerFind {
  _ArchiveFind(this._s);

  final _ArchiveBodyState _s;
  final ValueNotifier<FindStatus> _status = ValueNotifier(FindStatus.none);

  @override
  ValueListenable<FindStatus> get status => _status;

  @override
  void search(String query) {
    _s._setQuery(query);
    final n = _s._query.isEmpty ? 0 : _s._matches.length;
    _status.value = FindStatus(total: n, current: n > 0 ? 1 : 0);
  }

  @override
  void next() {}

  @override
  void previous() {}

  @override
  void clear() => search('');

  void dispose() => _status.dispose();
}
