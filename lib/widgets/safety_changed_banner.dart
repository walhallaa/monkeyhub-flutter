import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../keyboard/focusable_tap.dart';
import '../l10n/generated/app_localizations.dart';
import '../theme/theme_scope.dart';
import 'liquid_glass.dart';
import 'strip_pill.dart';

/// Height of a visible strip; the liquid chat style reserves exactly this.
const double kSafetyBannerHeight = 44.0;

/// "Safety number with Ada changed · REVIEW", in a DM whose other person's
/// account key changed (docs/design/e2ee.html 4.2). Zero height otherwise, so
/// the room screen mounts it unconditionally like the other strips.
class SafetyChangedBanner extends StatelessWidget {
  const SafetyChangedBanner({
    super.key,
    required this.name,
    required this.visible,
    required this.onReview,
    this.glass = false,
  });

  final String name;
  final bool visible;
  final VoidCallback onReview;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    Widget strip() {
      final text = l10n.safetyChangedBanner(name);
      final row = SizedBox(
        height: kSafetyBannerHeight,
        child: Row(
          children: [
            const SizedBox(width: 12),
            Icon(CupertinoIcons.lock_shield_fill, size: 18, color: theme.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.body.copyWith(color: theme.ink, fontSize: 15),
              ),
            ),
            const SizedBox(width: 6),
            StripPill(label: l10n.safetyChangedReview),
            const SizedBox(width: 8),
          ],
        ),
      );
      final tappable = FocusableTap(
        onTap: onReview,
        semanticLabel: text,
        radius: glass ? kStripGlassRadius : 0,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onReview,
          child: row,
        ),
      );
      if (glass) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: kStripGlassGutter),
          child: LiquidGlass(
            shape: LiquidGlassShape.rounded,
            radius: kStripGlassRadius,
            child: tappable,
          ),
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          color: theme.surfaceRaised,
          border: Border(bottom: BorderSide(color: theme.divider)),
        ),
        child: tappable,
      );
    }

    return AnimatedSize(
      duration: theme.motionFast,
      curve: theme.motionEntrance,
      alignment: Alignment.topCenter,
      child: visible
          ? strip()
          : const SizedBox(width: double.infinity, height: 0),
    );
  }
}
