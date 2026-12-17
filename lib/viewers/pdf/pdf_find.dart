import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import '../viewer_controller.dart';

/// The PDF's half of the shell's find bar: pdfrx's [PdfTextSearcher] behind
/// the [ViewerFind] contract.
///
/// The searcher scans page by page in the background, so [status] reports
/// `busy` while it is still walking the document and `total` grows as pages
/// are scanned. Highlighting is not done here: the body hands
/// `searcher.pageTextMatchPaintCallback` to the viewer, which paints every
/// match and the current one in the accent colour.
class PdfFind implements ViewerFind {
  PdfFind(this.searcher) {
    _unlisten = searcher.addListener(_sync);
  }

  final PdfTextSearcher searcher;
  late final VoidCallback _unlisten;
  final _status = ValueNotifier<FindStatus>(FindStatus.none);

  @override
  ValueListenable<FindStatus> get status => _status;

  void _sync() {
    final total = searcher.matches.length;
    final index = searcher.currentIndex;
    _status.value = FindStatus(
      total: total,
      current: total == 0 || index == null ? 0 : index + 1,
      busy: searcher.isSearching,
    );
  }

  @override
  void search(String query) {
    if (query.isEmpty) {
      searcher.resetTextSearch();
      _status.value = FindStatus.none;
      return;
    }
    // The shell already debounces keystrokes, so skip the searcher's own
    // half-second delay.
    searcher.startTextSearch(query, searchImmediately: true);
  }

  /// Steps to the next match, wrapping past the last one back to the first.
  @override
  void next() {
    final count = searcher.matches.length;
    if (count == 0) return;
    final at = searcher.currentIndex;
    searcher.goToMatchOfIndex(at == null || at + 1 >= count ? 0 : at + 1);
  }

  /// Steps back, wrapping past the first match to the last.
  @override
  void previous() {
    final count = searcher.matches.length;
    if (count == 0) return;
    final at = searcher.currentIndex;
    searcher.goToMatchOfIndex(at == null || at <= 0 ? count - 1 : at - 1);
  }

  @override
  void clear() {
    searcher.resetTextSearch();
    _status.value = FindStatus.none;
  }

  void dispose() {
    _unlisten();
    searcher.dispose();
    _status.dispose();
  }
}
