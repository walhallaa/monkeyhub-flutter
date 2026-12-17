import 'package:flutter/widgets.dart';

import '../backend/chat_api.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/chat_user.dart';
import '../theme/theme_scope.dart';
import '../theme/whisper_palette.dart';
import 'chrome_motion.dart';
import 'composer_context_card.dart';
import 'spring_press.dart';
import 'whisper_faces.dart';
import 'whisper_text.dart';

/// The whisper lane above the composer field: "Whispering to Ayşe and Can",
/// "Only they can see these messages", a stack of their faces, and a ×.
///
/// A thin shell over [ComposerContextCard] in its whisper tone, like the reply
/// card is: the rail, the sizing, the entrance and the retarget slide are the
/// card's. Tapping the body reopens the picker; the × ends whisper mode.
///
/// The once-per-account line ([showFirstUse]) sits inside the plate under the
/// content, with a "Got it". It is not a modal and never blocks sending.
class ComposerWhisperCard extends StatelessWidget {
  const ComposerWhisperCard({
    super.key,
    required this.people,
    required this.api,
    required this.onClose,
    required this.onOpenPicker,
    this.showFirstUse = false,
    this.onFirstUseDismissed,
  });

  /// Everyone on the list, in the order they are named.
  final List<ChatUser> people;
  final ChatApi? api;
  final VoidCallback onClose;
  final VoidCallback onOpenPicker;
  final bool showFirstUse;
  final VoidCallback? onFirstUseDismissed;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final w = theme.whisper;
    // First names, at most two before a count: a lane that read "Ayşe Demir,
    // Can Yilmaz and …" (or even "Ayşe, Can and De…") truncates before it says
    // who. Faces carry the rest.
    final names = whisperNames(
      l10n,
      [for (final p in people) p.displayName.split(' ').first],
      // Two names fit ("Ayşe and Can"); with more, one name and a count
      // ("Ayşe and 2 others"), since "Ayşe, Can and 1 other" still truncates.
      maxNamed: people.length <= 2 ? 2 : 1,
    );
    return ComposerContextCard(
      whisper: true,
      tone: w.hush,
      titleInk: w.ink,
      kick: GlyphKick.pop,
      leading: WhisperFaces(
        people: people,
        api: api,
        ringColor: theme.surface,
      ),
      // Retargeting (a different list) slides the text like a reply card does.
      contentKey: people.map((p) => p.id).join(','),
      title: l10n.whisperLaneTitle(names),
      line: l10n.whisperLaneHint,
      onCancel: onClose,
      onTap: onOpenPicker,
      semanticLabel:
          '${l10n.whisperLaneTitle(names)}. ${l10n.whisperChangeSemantic}',
      footer: showFirstUse
          ? _FirstUseLine(
              ink: w.ink,
              text: l10n.whisperFirstUse,
              action: l10n.whisperGotIt,
              onDismiss: onFirstUseDismissed,
            )
          : null,
    );
  }
}

class _FirstUseLine extends StatelessWidget {
  const _FirstUseLine({
    required this.ink,
    required this.text,
    required this.action,
    required this.onDismiss,
  });

  final Color ink;
  final String text;
  final String action;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: theme.bodySoft.copyWith(
                fontSize: 12.5,
                color: theme.inkSoft,
                height: 1.25,
              ),
            ),
          ),
          SpringPress(
            onTap: onDismiss,
            semanticLabel: action,
            child: SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Center(
                  child: Text(
                    action,
                    style: theme.bodySoft.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ink,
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
