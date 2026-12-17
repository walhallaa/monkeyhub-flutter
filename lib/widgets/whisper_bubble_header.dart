import 'package:flutter/widgets.dart';

import '../data/profile_scope.dart';
import '../l10n/generated/app_localizations.dart';
import '../data/settings_store.dart';
import '../models/chat_message.dart';
import '../theme/app_theme.dart';
import '../theme/theme_scope.dart';
import '../theme/whisper_palette.dart';
import 'spring_press.dart';
import 'whisper_glyph.dart';
import 'whisper_text.dart';

/// The sentence a whisper bubble opens with, and that a screen reader speaks
/// first: "Whisper to Ayşe and Can" on yours, "Whisper to you and Can" (or
/// "Whisper to you") on one you received. The tint is never the only signal.
String whisperHeaderText(
  BuildContext context,
  ChatMessage message,
  String? currentUserId,
) {
  final l10n = AppLocalizations.of(context);
  final mine = message.senderId == currentUserId;
  final ids = message.whisperTo ?? const <String>[];
  String nameOf(String id) {
    final n = context.profileName(id);
    return n == kProfileNamePlaceholder ? '' : n;
  }

  final names = <String>[];
  var unknown = 0;
  for (final id in ids) {
    if (!mine && id == currentUserId) continue;
    final n = nameOf(id);
    if (n.isEmpty) {
      unknown++;
    } else {
      names.add(n);
    }
  }
  if (mine) {
    return l10n.whisperTo(whisperNames(l10n, names, unknown: unknown));
  }
  if (names.isEmpty) {
    return unknown == 0
        ? l10n.whisperBubbleHeaderYou
        : l10n.whisperBubbleHeaderTheirsCount(unknown);
  }
  return l10n.whisperBubbleHeaderTheirs(
    whisperNames(l10n, names, unknown: unknown),
  );
}

/// The whisper header: glyph and sentence in the hush ink, caption size.
class WhisperBubbleHeader extends StatelessWidget {
  const WhisperBubbleHeader({
    super.key,
    required this.message,
    required this.currentUserId,
  });

  final ChatMessage message;
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    // On my own bubble the hush ink can sit on a saturated fill (edge-only
    // look, or a blue Material bubble): there it takes whichever of white or
    // near-black reads on that fill, not the teal.
    var ink = theme.whisper.ink;
    if (message.senderId == currentUserId) {
      final fill = SettingsStore.instance.whisperBubbleStyle ==
              WhisperBubbleStyle.tinted
          ? theme.whisper.mine(theme.bubbleFill(isMine: true))
          : theme.bubbleFill(isMine: true);
      final dark = fill.computeLuminance() > 0.5;
      ink = (dark ? const Color(0xFF0B1B1F) : const Color(0xFFFFFFFF))
          .withValues(alpha: 0.82);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        WhisperGlyphIcon(color: ink, size: 14),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            whisperHeaderText(context, message, currentUserId),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.bodySoft.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ink,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ],
    );
  }
}

/// One inline repair offered on a failed whisper bubble (docs 4.6): why it
/// failed ("Ali isn't in the group any more") and one tap that re-sends it to
/// the people who remain ("Send to Ayşe only").
class WhisperFix {
  const WhisperFix({
    required this.reason,
    required this.label,
    required this.onTap,
  });

  final String reason;
  final String label;
  final VoidCallback onTap;
}

/// The reason and its one-tap fix, under a failed whisper bubble.
class WhisperFixRow extends StatelessWidget {
  const WhisperFixRow({super.key, required this.fix, required this.isMine});

  final WhisperFix fix;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final w = theme.whisper;
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 6, right: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (fix.reason.isNotEmpty)
            Text(
              fix.reason,
              style: theme.bodySoft
                  .copyWith(fontSize: 12.5, color: theme.danger),
            ),
          SpringPress(
            onTap: fix.onTap,
            semanticLabel: fix.label,
            child: SizedBox(
              height: 44,
              child: Align(
                widthFactor: 1,
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: w.softWash,
                    border: Border.all(color: w.hairline, width: 0.8),
                  ),
                  child: Text(
                    fix.label,
                    style: theme.bodySoft.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: w.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
