import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/layout.dart';
import '../../theme/motion.dart';
import '../../theme/theme_scope.dart';
import 'pdf_outline.dart';

/// The "12 / 48" readout floating bottom-centre while the document moves.
///
/// Solid, not glass: it hides again within two seconds and a backdrop blur
/// would cost a rasterisation pass over a page-sized PDF texture for nothing.
/// Hit-testing is off (it is a readout), and it fades through [MotionScope].
class PdfPagePill extends StatelessWidget {
  const PdfPagePill({
    super.key,
    required this.visible,
    required this.page,
    required this.total,
  });

  final bool visible;
  final int page;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final motion = MotionScope.of(context);
    return Positioned(
      left: 0,
      right: 0,
      bottom: edgeToEdgeBottom(context, 16),
      child: IgnorePointer(
        child: Center(
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: motion.d(Duration(milliseconds: visible ? 120 : 260)),
            curve: motion.c(Curves.easeOut),
            child: Semantics(
              liveRegion: true,
              label: AppLocalizations.of(context)
                  .fileViewerPdfPageOfTotal(page, total),
              child: ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.surfaceRaised,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: theme.divider, width: 0.5),
                    boxShadow: [
                      BoxShadow(
                        color: theme.ink.withValues(alpha: 0.16),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    child: Text(
                      '$page / $total',
                      style: theme.bodyEmph.copyWith(
                        fontSize: 14,
                        color: theme.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The draggable thumb on the right edge, like iOS Files: it tracks the
/// scroll position while the document moves, and dragging it jumps the
/// document, with the page number floating beside the finger.
///
/// It only takes touches on the thumb itself (a 40pt wide hit box), so the
/// pinch and pan gestures of the page area are never competed with, and it
/// takes none at all while hidden.
class PdfScrubber extends StatefulWidget {
  const PdfScrubber({
    super.key,
    required this.controller,
    required this.visible,
    required this.page,
    required this.total,
    required this.onDragging,
  });

  final PdfViewerController controller;
  final bool visible;
  final int page;
  final int total;

  /// Tells the body to keep the chrome up while a finger is on the thumb.
  final ValueChanged<bool> onDragging;

  @override
  State<PdfScrubber> createState() => _PdfScrubberState();
}

class _PdfScrubberState extends State<PdfScrubber> {
  static const _thumbH = 52.0;
  static const _hitW = 40.0;
  bool _dragging = false;

  void _drag(double dy, double track) {
    final c = widget.controller;
    if (!c.isReady) return;
    final visible = c.visibleRect;
    final range = c.documentSize.height - visible.height;
    if (range <= 0) return;
    final y = scrubFraction(dy, track, _thumbH) * range;
    final m = c.value.clone();
    final zoom = m.storage[0];
    m.setTranslationRaw(m.storage[12], -y * zoom, 0);
    c.value = m;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final motion = MotionScope.of(context);
    final shown = widget.visible || _dragging;
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, box) {
          // Leave room above the page pill and the notch/home bar.
          final top = 8.0;
          final track = box.maxHeight - top - edgeToEdgeBottom(context, 8);
          return ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final c = widget.controller;
              var fraction = 0.0;
              var scrollable = false;
              if (c.isReady) {
                final v = c.visibleRect;
                final range = c.documentSize.height - v.height;
                scrollable = range > 1 && widget.total > 1;
                if (scrollable) fraction = (v.top / range).clamp(0.0, 1.0);
              }
              if (!scrollable) return const SizedBox.shrink();
              final thumbTop = top + fraction * (track - _thumbH);
              return Stack(
                children: [
                  Positioned(
                    top: thumbTop,
                    right: 0,
                    width: _hitW + (_dragging ? 80 : 0),
                    height: _thumbH,
                    child: IgnorePointer(
                      ignoring: !shown,
                      child: Semantics(
                        slider: true,
                        label: AppLocalizations.of(context).fileViewerPdfScrubber,
                        value: '${widget.page} / ${widget.total}',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragStart: (d) {
                            setState(() => _dragging = true);
                            widget.onDragging(true);
                          },
                          onVerticalDragUpdate: (d) {
                            final box = context.findRenderObject() as RenderBox;
                            final local = box.globalToLocal(d.globalPosition);
                            _drag(local.dy - top, track);
                          },
                          onVerticalDragEnd: (_) => _end(),
                          onVerticalDragCancel: _end,
                          child: AnimatedOpacity(
                            opacity: shown ? 1 : 0,
                            duration: motion.d(
                              Duration(milliseconds: shown ? 100 : 300),
                            ),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_dragging)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _Bubble(
                                        text: '${widget.page} / ${widget.total}',
                                      ),
                                    ),
                                  AnimatedContainer(
                                    duration:
                                        motion.d(const Duration(milliseconds: 140)),
                                    width: _dragging ? 8 : 5,
                                    height: _dragging ? _thumbH : 40,
                                    margin: const EdgeInsets.only(right: 3),
                                    decoration: BoxDecoration(
                                      color: _dragging
                                          ? theme.accent
                                          : theme.inkMuted.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  void _end() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    widget.onDragging(false);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.divider, width: 0.5),
        boxShadow: [
          BoxShadow(
            color: theme.ink.withValues(alpha: 0.16),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          text,
          style: theme.bodyEmph.copyWith(
            color: theme.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
