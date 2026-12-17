import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../data/settings_store.dart';
import 'capture_glyphs.dart' show GlyphGridPainter;

/// THE whisper glyph: drawn, in the app's line-glyph grammar (24-unit grid,
/// shared stroke, round caps), in one of three looks the viewer picks in
/// Settings (`SettingsStore.whisperGlyph`): two bubbles leaning together
/// (default), a listening ear, or a finger to the lips.
///
/// One widget for every place a whisper is marked (lane, send disc, bubble
/// header, chat-list preview, send options, picker), so a change of look in
/// Settings reaches all of them at once. [look] overrides the setting, for
/// the Settings page's own tiles.
class WhisperGlyphIcon extends StatelessWidget {
  const WhisperGlyphIcon({
    super.key,
    required this.color,
    this.size = 16,
    this.look,
  });

  final Color color;
  final double size;
  final WhisperGlyph? look;

  @override
  Widget build(BuildContext context) {
    if (look case final fixed?) return _draw(fixed);
    return ListenableBuilder(
      listenable: SettingsStore.instance,
      builder: (_, __) => _draw(SettingsStore.instance.whisperGlyph),
    );
  }

  Widget _draw(WhisperGlyph g) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.square(size),
            painter: _WhisperGlyphPainter(color, g),
          ),
        ),
      );
}

class _WhisperGlyphPainter extends GlyphGridPainter {
  const _WhisperGlyphPainter(super.color, this.glyph);

  final WhisperGlyph glyph;

  @override
  void draw(Canvas canvas, Paint line, Paint fill) {
    switch (glyph) {
      case WhisperGlyph.leaningBubbles:
        _bubbles(canvas, line, fill);
      case WhisperGlyph.ear:
        _ear(canvas, line);
      case WhisperGlyph.hush:
        _hush(canvas, line, fill);
    }
  }

  /// Two speech bubbles leaning in to each other: a big one in front (lower
  /// left, tail down-left) partly hiding a smaller one behind it (upper right,
  /// tail down-right), with three quiet dots in the front one. Overlapping, not
  /// side by side: two separate small bubbles read as noise at 14pt.
  void _bubbles(Canvas canvas, Paint line, Paint fill) {
    Path bubble(Rect r, double radius, bool tailLeft, double lean) {
      final dir = tailLeft ? -1.0 : 1.0;
      final tailX = tailLeft ? r.left + radius * 0.9 : r.right - radius * 0.9;
      // One outline: the tail is unioned into the body, so no stroke crosses
      // the bubble where the tail meets it.
      final p = Path.combine(
        PathOperation.union,
        Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius))),
        Path()
          ..moveTo(tailX - dir * 1.8, r.bottom - 1.2)
          ..lineTo(tailX + dir * 1.2, r.bottom + 3.0)
          ..lineTo(tailX + dir * 1.8, r.bottom - 1.2)
          ..close(),
      );
      return p.transform(_rotationAbout(r.center, lean * math.pi / 180));
    }

    final back = bubble(const Rect.fromLTWH(10.2, 3.0, 11.2, 8.6), 3.6, false, 7);
    final front = bubble(const Rect.fromLTWH(2.4, 8.6, 13.6, 9.8), 4.2, true, -5);
    // The back bubble stops short of the front one's outline, with a gap
    // about one stroke wide, so the two never merge into one knot.
    canvas.save();
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(const Rect.fromLTWH(0, 0, 24, 24)),
        _inflated(front, line.strokeWidth * 1.4),
      ),
    );
    canvas.drawPath(back, line);
    canvas.restore();
    canvas.drawPath(front, line);
    // Three dots, a touch smaller than the stroke's own weight would suggest.
    final r = line.strokeWidth * 0.62;
    final dots = [const Offset(5.9, 13.7), const Offset(9.2, 13.4), const Offset(12.5, 13.1)];
    for (final d in dots) {
      canvas.drawCircle(d, r, fill);
    }
  }

  /// A column-major 4x4 rotation of [radians] about [c], for [Path.transform].
  static Float64List _rotationAbout(Offset c, double radians) {
    final cos = math.cos(radians), sin = math.sin(radians);
    return Float64List.fromList([
      cos, sin, 0, 0, //
      -sin, cos, 0, 0, //
      0, 0, 1, 0, //
      c.dx - cos * c.dx + sin * c.dy, c.dy - sin * c.dx - cos * c.dy, 0, 1,
    ]);
  }

  /// [path] grown outward by [by]: its own stroke outline, unioned with it.
  Path _inflated(Path path, double by) {
    final out = Path()..addPath(path, Offset.zero);
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 0.5) {
        final t = m.getTangentForOffset(d);
        if (t != null) out.addOval(Rect.fromCircle(center: t.position, radius: by));
      }
    }
    return out;
  }

  /// A listening ear with two soft arcs of sound coming in.
  void _ear(Canvas canvas, Paint line) {
    final outer = Path()
      ..moveTo(9.2, 10.2)
      ..cubicTo(9.2, 6.4, 11.6, 4.2, 14.6, 4.2)
      ..cubicTo(18.0, 4.2, 20.0, 6.8, 20.0, 9.6)
      ..cubicTo(20.0, 14.0, 15.6, 14.6, 15.6, 18.2)
      ..cubicTo(15.6, 20.0, 14.2, 20.8, 12.8, 20.8)
      ..cubicTo(11.2, 20.8, 10.0, 19.8, 9.7, 18.2);
    canvas.drawPath(outer, line);
    final inner = Path()
      ..moveTo(13.0, 11.8)
      ..cubicTo(12.6, 9.6, 14.0, 8.2, 15.6, 8.4)
      ..cubicTo(17.0, 8.6, 17.4, 10.2, 16.6, 11.4);
    canvas.drawPath(inner, line);
    canvas.drawArc(
        const Rect.fromLTWH(1.6, 8.6, 5.6, 6.4), -1.0, 2.0, false, line);
    canvas.drawArc(
        const Rect.fromLTWH(3.6, 5.6, 8.6, 12.4), 2.3, 1.2, false, line);
  }

  /// The "shh" face: a head with closed eyes, and a finger standing across
  /// the lips. The finger runs past the chin so it reads as a finger, not a
  /// stem the mouth sits on; the head and lips stop short of it.
  void _hush(Canvas canvas, Paint line, Paint fill) {
    final finger = RRect.fromRectAndRadius(
      const Rect.fromLTWH(12.6, 12.2, 3.4, 10.6),
      const Radius.circular(1.7),
    );
    final cut = Path()..addRRect(finger.inflate(line.strokeWidth * 0.9));
    canvas.save();
    canvas.clipPath(Path.combine(
      PathOperation.difference,
      Path()..addRect(const Rect.fromLTWH(0, 0, 24, 24)),
      cut,
    ));
    canvas.drawCircle(const Offset(12, 11.2), 9.0, line);
    // Closed eyes: two soft downward arcs.
    canvas.drawArc(const Rect.fromLTWH(6.6, 7.4, 3.6, 2.6), 0.2, 2.74, false, line);
    canvas.drawArc(const Rect.fromLTWH(13.8, 7.4, 3.6, 2.6), 0.2, 2.74, false, line);
    // Pursed lips.
    canvas.drawLine(const Offset(9.0, 15.4), const Offset(17.0, 15.4), line);
    canvas.restore();
    canvas.drawRRect(finger, line);
  }

  @override
  bool shouldRepaint(_WhisperGlyphPainter old) =>
      old.color != color || old.glyph != glyph;
}
