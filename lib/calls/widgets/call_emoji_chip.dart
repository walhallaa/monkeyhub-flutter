import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../keyboard/focusable_tap.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../widgets/liquid_glass.dart';

/// The four verification emoji of a sealed 1:1 call, Telegram style: a small
/// chip in the corner that springs open into a card saying what the emoji
/// mean, and collapses crisply on a tap.
///
/// Never blurs: it lives under the call chrome's fade, and the expand is an
/// animation, so both states are the opaque media fill. Content scales from
/// the top trailing corner instead of resizing, so the expand is one
/// transform and no layout.
class CallEmojiChip extends StatefulWidget {
  const CallEmojiChip({super.key, required this.emoji, required this.peerName});

  final List<String> emoji;
  final String peerName;

  @override
  State<CallEmojiChip> createState() => _CallEmojiChipState();
}

class _CallEmojiChipState extends State<CallEmojiChip>
    with SingleTickerProviderStateMixin {
  static const _spring = SpringDescription(mass: 1, stiffness: 520, damping: 22);
  static const _cardWidth = 272.0;

  /// 0 = chip, 1 = card. The spring overshoots past 1; the fade clamps.
  late final AnimationController _t = AnimationController.unbounded(vsync: this);
  bool _open = false;

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _set(bool open) {
    if (_open == open) return;
    setState(() => _open = open);
    if (open) {
      _t.animateWith(SpringSimulation(_spring, _t.value, 1, 0));
    } else {
      _t.animateTo(0,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeInCubic);
    }
  }

  Widget _row(double size) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in widget.emoji)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size * 0.12),
              child: Text(e, style: TextStyle(fontSize: size, height: 1.15)),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final t = _t.value;
        final showCard = _open || t > 0.001;
        final chipFade = (1 - t * 3).clamp(0.0, 1.0);
        return Stack(
          alignment: Alignment.topRight,
          children: [
            Opacity(
              opacity: chipFade,
              child: IgnorePointer(
                ignoring: _open,
                child: FocusableTap(
                  onTap: () => _set(true),
                  semanticLabel: l10n.callEmojiSemantic,
                  radius: 16,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _set(true),
                    child: _surface(
                    radius: 16,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 5),
                    child: _row(15),
                  ),
                  ),
                ),
              ),
            ),
            if (showCard)
              Opacity(
                opacity: (t * 2).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.28 + 0.72 * t,
                  alignment: Alignment.topRight,
                  child: FocusableTap(
                    onTap: () => _set(false),
                    semanticLabel: l10n.callEmojiTitle,
                    radius: 22,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _set(false),
                      child: _surface(
                      radius: 22,
                      width: _cardWidth,
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _row(30),
                          const SizedBox(height: 12),
                          Text(
                            l10n.callEmojiTitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: MediaGlass.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            l10n.callEmojiBody(widget.peerName),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: MediaGlass.inkDim,
                              fontSize: 13.5,
                              height: 1.3,
                            ),
                          ),
                        ],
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
  }

  Widget _surface({
    required double radius,
    required EdgeInsets padding,
    required Widget child,
    double? width,
  }) =>
      Material(
        type: MaterialType.transparency,
        child: Container(
          width: width,
          padding: padding,
          decoration: BoxDecoration(
            color: MediaGlass.stillFill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: MediaGlass.stroke),
            boxShadow: const [MediaGlass.shadow],
          ),
          child: child,
        ),
      );
}
