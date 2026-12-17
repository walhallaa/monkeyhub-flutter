import 'package:flutter/foundation.dart';
import 'package:re_editor/re_editor.dart';

import '../viewer_controller.dart';

/// The shell's find bar driving `re_editor`'s own find engine.
///
/// The shell owns the field and the count; re_editor owns matching (in its
/// isolate), painting every match in the editor's highlight colour and
/// selecting the current one. This only translates: a query becomes the
/// find controller's input text, and its result becomes a [FindStatus].
class CodeViewerFind implements ViewerFind {
  CodeViewerFind(this.find, this.code) {
    find.addListener(_sync);
  }

  final CodeFindController find;
  final CodeLineEditingController code;
  final ValueNotifier<FindStatus> _status = ValueNotifier(FindStatus.none);

  @override
  ValueListenable<FindStatus> get status => _status;

  @override
  void search(String query) {
    if (find.value == null) {
      if (query.isEmpty) return;
      // Opens the engine. It also autofills the field from a selection, which
      // the assignment below immediately overrides.
      find.findMode();
    }
    if (find.findInputController.text != query) {
      find.findInputController.text = query;
    }
  }

  @override
  void next() {
    find.nextMatch();
    _reveal();
  }

  @override
  void previous() {
    find.previousMatch();
    _reveal();
  }

  @override
  void clear() {
    if (find.value != null) find.close();
    _status.value = FindStatus.none;
  }

  void _sync() {
    final v = find.value;
    final result = v?.result;
    final total = result?.matches.length ?? 0;
    _status.value = FindStatus(
      total: total,
      current: total == 0 ? 0 : result!.index + 1,
      busy: v?.searching ?? false,
    );
    if (total > 0) _reveal();
  }

  /// re_editor scrolls to the current match itself only while the editor is
  /// unfocused; the shell's field normally holds focus, but a body that was
  /// tapped into first would otherwise not follow `next`.
  void _reveal() {
    final sel = find.currentMatchSelection;
    if (sel == null) return;
    try {
      code.makePositionCenterIfInvisible(sel.start);
    } catch (_) {
      // Not laid out yet; the editor's own listener will catch up.
    }
  }

  void dispose() {
    find.removeListener(_sync);
    _status.dispose();
  }
}
