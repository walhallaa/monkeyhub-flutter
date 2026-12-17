import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../services/link_opener.dart';
import '../../services/memory_trim.dart';
import '../../theme/app_theme.dart';
import '../../theme/theme_preference.dart' show AppThemeBrightness;
import '../../theme/theme_scope.dart';
import '../../ui/foundation/caps.dart';
import '../../widgets/adaptive_sheet.dart';
import '../../widgets/app_spinner.dart';
import '../../widgets/empty_state.dart';
import '../viewer_controller.dart';
import 'pdf_chrome.dart';
import 'pdf_find.dart';
import 'pdf_sheets.dart';

/// The PDF body of the file viewer (read-only this phase).
///
/// pdfrx (PDFium) does the rendering, pan/pinch, text selection, link
/// hit-testing and the PageDown/Space/Home/End keys; this widget adds the
/// house look (soft shadows, rounded pages on the theme's sunken
/// background), the page pill and edge scrubber, find, the contents and page
/// grid sheets, the password flow and the double-tap zoom.
///
/// Pages are shown as authored: no dark-mode inversion.
class PdfBody extends StatefulWidget {
  const PdfBody({super.key, required this.ctx});

  final ViewerBodyContext ctx;

  @override
  State<PdfBody> createState() => _PdfBodyState();
}

class _PdfBodyState extends State<PdfBody> {
  static const _idle = Duration(milliseconds: 1500);

  /// Bumped to rebuild the viewer from scratch (the "Enter password" retry).
  int _generation = 0;
  int _passwordAttempts = 0;

  final _pdf = PdfViewerController();
  late final PdfFind _find;
  PdfDocument? _document;
  List<PdfOutlineNode> _outline = const [];

  int _page = 1;
  int _total = 0;
  bool _active = false;
  bool _scrubbing = false;
  Timer? _idleTimer;

  // pdfrx keeps its own bounded page-image cache (100 MB); under memory
  // pressure ask the live viewer to drop everything off screen.
  static _PdfBodyState? _live;
  static bool _trimRegistered = false;

  @override
  void initState() {
    super.initState();
    _find = PdfFind(PdfTextSearcher(_pdf));
    widget.ctx.controller.configure(find: _find);
    _pdf.addListener(_onMoved);
    _live = this;
    if (!_trimRegistered) {
      _trimRegistered = true;
      MemoryTrim.instance.register(() {
        final live = _live;
        if (live != null && live.mounted && live._pdf.isReady) {
          live._pdf.releaseCachedResources(keepVisible: true);
        }
      });
    }
  }

  @override
  void dispose() {
    if (identical(_live, this)) _live = null;
    _idleTimer?.cancel();
    _pdf.removeListener(_onMoved);
    _find.dispose();
    super.dispose();
  }

  // ---- chrome visibility ----------------------------------------------

  /// pdfrx reports page and matrix changes from layout; a setState there
  /// would rebuild mid-frame, so defer to after it.
  void _later(VoidCallback fn) {
    if (!mounted) return;
    final phase = WidgetsBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fn();
      });
    } else {
      fn();
    }
  }

  void _onMoved() {
    if (!_active) _later(() => setState(() => _active = true));
    _armIdle();
  }

  void _armIdle() {
    _idleTimer?.cancel();
    if (_scrubbing) return;
    _idleTimer = Timer(_idle, () {
      if (mounted && !_scrubbing) setState(() => _active = false);
    });
  }

  void _onScrubbing(bool value) {
    setState(() {
      _scrubbing = value;
      if (value) _active = true;
    });
    if (!value) _armIdle();
  }

  // ---- document lifecycle ---------------------------------------------

  void _onReady(PdfDocument document, PdfViewerController controller) {
    _document = document;
    _total = document.pages.length;
    _publishStatus();
    _publishActions();
    document.loadOutline().then((outline) {
      if (!mounted || _document != document) return;
      _outline = outline;
      if (outline.isNotEmpty) _publishActions();
    }).catchError((_) {});
  }

  void _onPage(int? page) {
    if (page == null) return;
    _later(() {
      setState(() => _page = page);
      _publishStatus();
    });
  }

  void _publishStatus() {
    if (_total == 0) return;
    widget.ctx.controller.status =
        AppLocalizations.of(context).fileViewerPdfPageOfTotal(_page, _total);
  }

  void _publishActions() {
    final l10n = AppLocalizations.of(context);
    widget.ctx.controller.actions = [
      if (_outline.isNotEmpty)
        ViewerMenuAction(
          label: l10n.fileViewerPdfContents,
          icon: CupertinoIcons.list_bullet,
          onSelected: _showOutline,
        ),
      if (_total > 1)
        ViewerMenuAction(
          label: l10n.fileViewerPdfPages,
          icon: CupertinoIcons.square_grid_2x2,
          onSelected: _showPages,
        ),
    ];
  }

  Future<void> _showOutline() async {
    final dest = await showAdaptiveSheet<PdfDest>(
      context,
      builder: (_) => PdfOutlineSheet(outline: _outline),
    );
    if (dest != null && mounted && _pdf.isReady) _pdf.goToDest(dest);
  }

  Future<void> _showPages() async {
    final document = _document;
    if (document == null) return;
    final page = await showAdaptiveSheet<int>(
      context,
      builder: (_) => PdfThumbnailsSheet(document: document, current: _page),
    );
    if (page != null && mounted && _pdf.isReady) {
      _pdf.goToPage(pageNumber: page);
    }
  }

  // ---- password -------------------------------------------------------

  /// pdfrx calls this again after every wrong guess, until it gets a valid
  /// password or null (cancel), which fails the load with a password error
  /// that the error state turns into a retry button.
  Future<String?> _askPassword() async {
    if (!mounted) return null;
    final wrong = _passwordAttempts++ > 0;
    return showAdaptiveSheet<String>(
      context,
      isDismissible: true,
      builder: (_) => PdfPasswordSheet(wrong: wrong),
    );
  }

  void _retry() {
    setState(() {
      _generation++;
      _passwordAttempts = 0;
      _document = null;
      _total = 0;
    });
  }

  // ---- gestures and paint ---------------------------------------------

  /// Double tap toggles fit-width and 2.5x around the tapped point.
  bool _onTap(
    BuildContext context,
    PdfViewerController c,
    PdfViewerGeneralTapHandlerDetails d,
  ) {
    if (d.type != PdfViewerGeneralTapType.doubleTap) return false;
    final fit = c.coverScale;
    final zoomedIn = c.currentZoom > fit * 1.15;
    c.zoomOnLocalPosition(
      localPosition: d.localPosition,
      newZoom: zoomedIn ? fit : fit * 2.5,
    );
    return true;
  }

  void _onLink(PdfLink link) {
    final url = link.url;
    if (url != null) {
      LinkOpener.open(context, url.toString());
    } else if (link.dest != null) {
      _pdf.goToDest(link.dest);
    }
  }

  /// Rounds the page corners by painting the four outer wedges in the
  /// background colour: the page image itself is a plain rectangle.
  void _roundCorners(Color background, Canvas canvas, Rect rect, PdfPage page) {
    const radius = 6.0;
    final wedges = Path.combine(
      PathOperation.difference,
      Path()..addRect(rect),
      Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(radius))),
    );
    canvas.drawPath(wedges, Paint()..color = background);
  }

  Widget _error(BuildContext context, Object error) {
    final l10n = AppLocalizations.of(context);
    final password = error is PdfPasswordException;
    return ColoredBox(
      color: ThemeScope.of(context).surfaceSunken,
      child: Center(
        child: EmptyState(
          icon: password
              ? CupertinoIcons.lock_fill
              : CupertinoIcons.exclamationmark_triangle,
          title: password
              ? l10n.fileViewerPdfPasswordTitle
              : l10n.fileViewerPdfCantOpenTitle,
          message: password ? null : l10n.fileViewerPdfCantOpenBody,
          actionLabel: password ? l10n.fileViewerPdfEnterPassword : null,
          onAction: password ? _retry : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = ThemeScope.of(context);
    final ctx = widget.ctx;
    return Stack(
      fit: StackFit.expand,
      children: [
        PdfViewer.data(
          ctx.bytes,
          key: ValueKey(_generation),
          sourceName: '${ctx.fileName}#$_generation',
          controller: _pdf,
          passwordProvider: _askPassword,
          params: PdfViewerParams(
            backgroundColor: theme.surfaceSunken,
            margin: 12,
            // A shadow is dark on every theme: `ink` is near-white on a dark
            // one and would make the pages glow instead of lift.
            pageDropShadow: BoxShadow(
              color: const Color(0xFF000000)
                  .withValues(alpha: theme.isLight ? 0.14 : 0.45),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
            matchTextColor: theme.accent.withValues(alpha: 0.28),
            activeMatchTextColor: theme.accent.withValues(alpha: 0.6),
            pagePaintCallbacks: [
              (canvas, rect, page) =>
                  _roundCorners(theme.surfaceSunken, canvas, rect, page),
              _find.searcher.pageTextMatchPaintCallback,
            ],
            textSelectionParams: const PdfTextSelectionParams(),
            linkHandlerParams: PdfLinkHandlerParams(
              onLinkTap: _onLink,
              linkColor: theme.accent.withValues(alpha: 0.1),
            ),
            onGeneralTap: _onTap,
            onViewerReady: _onReady,
            onPageChanged: _onPage,
            keyHandlerParams: PdfViewerKeyHandlerParams(
              autofocus: Caps.physicalKeyboard,
            ),
            loadingBannerBuilder: (context, _, _) =>
                const Center(child: AppSpinner(radius: 12)),
            errorBannerBuilder: (context, error, _, _) =>
                _error(context, error),
          ),
        ),
        PdfScrubber(
          controller: _pdf,
          visible: _active,
          page: _page,
          total: _total,
          onDragging: _onScrubbing,
        ),
        PdfPagePill(
          visible: _active && _total > 1,
          page: _page,
          total: _total,
        ),
      ],
    );
  }
}
