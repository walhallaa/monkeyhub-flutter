import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'viewer_kind.dart';
import 'viewer_source.dart';

/// Where a search inside the open document stands, for the find bar.
@immutable
class FindStatus {
  const FindStatus({this.total = 0, this.current = 0, this.busy = false});

  /// Matches found so far.
  final int total;

  /// 1-based index of the selected match; 0 when there is none.
  final int current;

  /// Still searching (a PDF searches page by page); [total] grows meanwhile.
  final bool busy;

  static const none = FindStatus();
}

/// What a body offers the shell's find bar. The body owns the matching and
/// the highlighting; the shell owns the field, the count and the keys.
abstract class ViewerFind {
  ValueListenable<FindStatus> get status;

  /// Runs [query] (empty clears). Called on every keystroke, debounced by
  /// the shell; a body that searches asynchronously cancels the last run.
  void search(String query);
  void next();
  void previous();

  /// The find bar closed: drop highlights.
  void clear();
}

/// A body's own entry in the shell's "more" menu (Outline, Encoding…).
@immutable
class ViewerMenuAction {
  const ViewerMenuAction({
    required this.label,
    required this.icon,
    required this.onSelected,
  });
  final String label;
  final IconData icon;
  final VoidCallback onSelected;
}

/// The shell ↔ body contract for the file viewer.
///
/// The shell (`FileViewerScreen`) owns the chrome: bar, find bar, Edit/Done,
/// share, send-a-copy, the close guard. A body (one per [ViewerKind]) owns
/// the content and tells the shell, through this, what it supports. Bodies
/// call [configure] once from `initState`; everything else as it changes.
class ViewerController extends ChangeNotifier {
  ViewerController({required this.openNested});

  /// Opens another document in a viewer pushed over this one: an archive
  /// entry, a linked file.
  final void Function(ViewerSource source) openNested;

  bool _editable = false;
  bool _editing = false;
  bool _dirty = false;
  ViewerFind? _find;
  Future<Uint8List> Function()? _export;
  String? _status;
  List<ViewerMenuAction> _actions = const [];

  /// Whether the Edit button shows.
  bool get editable => _editable;

  /// Edit mode is on. Bodies listen and switch read-only off; the shell
  /// flips it from the Edit/Done button and ⌘E.
  bool get editing => _editing;

  /// There are changes the original does not have. Drives the "Edited" tag,
  /// the Send/Save actions and the close guard.
  bool get dirty => _dirty;

  ViewerFind? get find => _find;
  String? get status => _status;
  List<ViewerMenuAction> get actions => _actions;

  /// Produces the edited file's bytes. Set when [editable].
  Future<Uint8List> Function()? get exportEdited => _export;

  void configure({
    bool editable = false,
    ViewerFind? find,
    Future<Uint8List> Function()? exportEdited,
    List<ViewerMenuAction> actions = const [],
  }) {
    assert(!editable || exportEdited != null,
        'an editable body must say how to export its edits');
    _editable = editable;
    _find = find;
    _export = exportEdited;
    _actions = actions;
    _notifyLater();
  }

  /// Replaces the body's menu entries (an action that only exists once a
  /// document has an outline, say).
  set actions(List<ViewerMenuAction> value) {
    _actions = value;
    _notifyLater();
  }

  set editing(bool value) {
    if (value == _editing || (value && !_editable)) return;
    _editing = value;
    notifyListeners();
  }

  void markDirty([bool value = true]) {
    if (value == _dirty) return;
    _dirty = value;
    _notifyLater();
  }

  /// A short line under the title: "Page 3 of 48", "UTF-16 · 1,204 lines".
  set status(String? value) {
    if (value == _status) return;
    _status = value;
    _notifyLater();
  }

  // Bodies configure from initState and report from build/layout; a
  // synchronous notify there would rebuild the shell mid-build.
  bool _scheduled = false;
  bool _disposed = false;
  void _notifyLater() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) notifyListeners();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Everything a body is built from.
@immutable
class ViewerBodyContext {
  const ViewerBodyContext({
    required this.bytes,
    required this.source,
    required this.kind,
    required this.controller,
  });

  final Uint8List bytes;
  final ViewerSource source;
  final ViewerKind kind;
  final ViewerController controller;

  String get fileName => source.fileName;
}
