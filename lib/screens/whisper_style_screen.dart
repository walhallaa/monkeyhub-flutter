import 'package:flutter/material.dart';

import '../data/settings_store.dart';
import '../l10n/generated/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/theme_scope.dart';
import '../theme/whisper_palette.dart';
import '../widgets/ios_kit.dart';
import '../widgets/settings_pickers.dart';
import '../widgets/whisper_glyph.dart';

/// Settings → Chats → Whispers: which icon marks a whisper, and how a whisper
/// bubble is painted. Both are local to this device and change only how
/// things LOOK, never what is sent; a live preview row shows the chosen look.
class WhisperStyleScreen extends StatelessWidget {
  const WhisperStyleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SettingsStore.instance,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final theme = ThemeScope.of(context);
        final store = SettingsStore.instance;
        return SettingsPage(
          title: l10n.whisperSettingsTitle,
          children: [
            // The live preview first: a choice below is judged against it.
            const _PreviewRow(),
            GroupedHeader(l10n.whisperSettingsIconHeader),
            PreviewChoiceTiles<WhisperGlyph>(
              selected: store.whisperGlyph,
              aspectRatio: 1.1,
              onChanged: (v) {
                pickFeedback();
                store.setWhisperGlyph(v);
              },
              choices: [
                for (final (g, label) in [
                  (WhisperGlyph.leaningBubbles, l10n.whisperGlyphBubbles),
                  (WhisperGlyph.ear, l10n.whisperGlyphEar),
                  (WhisperGlyph.hush, l10n.whisperGlyphHush),
                ])
                  PreviewChoice(
                    value: g,
                    label: label,
                    preview: Center(
                      child: WhisperGlyphIcon(
                        look: g,
                        color: theme.whisper.ink,
                        size: 34,
                      ),
                    ),
                  ),
              ],
            ),
            GroupedHeader(l10n.whisperSettingsBubbleHeader),
            PreviewChoiceTiles<WhisperBubbleStyle>(
              selected: store.whisperBubbleStyle,
              aspectRatio: 1.5,
              onChanged: (v) {
                pickFeedback();
                store.setWhisperBubbleStyle(v);
              },
              choices: [
                PreviewChoice(
                  value: WhisperBubbleStyle.tinted,
                  label: l10n.whisperStyleTinted,
                  preview: const Padding(
                    padding: EdgeInsets.all(10),
                    child: WhisperPreviewBubble(
                        style: WhisperBubbleStyle.tinted, compact: true),
                  ),
                ),
                PreviewChoice(
                  value: WhisperBubbleStyle.edgeOnly,
                  label: l10n.whisperStyleEdge,
                  preview: const Padding(
                    padding: EdgeInsets.all(10),
                    child: WhisperPreviewBubble(
                        style: WhisperBubbleStyle.edgeOnly, compact: true),
                  ),
                ),
              ],
            ),
            GroupedFooter(l10n.whisperSettingsFooter),
          ],
        );
      },
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow();

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: theme.background,
        borderRadius: BorderRadius.circular(theme.radiusLg),
        border: Border.all(color: theme.ink.withValues(alpha: 0.08)),
      ),
      child: const Align(
        alignment: Alignment.centerLeft,
        child: WhisperPreviewBubble(),
      ),
    );
  }
}

/// A received whisper bubble drawn from the same tokens as the transcript's,
/// for the settings page's preview row and tiles. [style] and [glyph] default
/// to the saved choice.
class WhisperPreviewBubble extends StatelessWidget {
  const WhisperPreviewBubble({
    super.key,
    this.style,
    this.glyph,
    this.compact = false,
  });

  final WhisperBubbleStyle? style;
  final WhisperGlyph? glyph;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final store = SettingsStore.instance;
    final tinted =
        (style ?? store.whisperBubbleStyle) == WhisperBubbleStyle.tinted;
    final w = theme.whisper;
    final base = theme.bubbleFill(isMine: false);
    final fill = tinted ? Color.alphaBlend(w.wash, base) : base;
    final radius = BorderRadius.circular(compact ? 12 : 18);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 140 : 260),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: radius,
          border: tinted ? null : Border.all(color: w.hairline, width: 1),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: compact ? 8 : 14, vertical: compact ? 6 : 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WhisperGlyphIcon(
                      look: glyph, color: w.ink, size: compact ? 11 : 14),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      l10n.whisperBubbleHeaderYou,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.bodySoft.copyWith(
                        fontSize: compact ? 9.5 : 12,
                        fontWeight: FontWeight.w600,
                        color: w.ink,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: compact ? 2 : 4),
              Text(
                l10n.whisperPreviewText,
                style: theme.body.copyWith(
                  fontSize: compact ? 11 : 16,
                  color: theme.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
