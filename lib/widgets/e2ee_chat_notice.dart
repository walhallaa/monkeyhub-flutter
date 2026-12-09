import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../keyboard/focusable_tap.dart';
import '../l10n/generated/app_localizations.dart';
import '../theme/theme_scope.dart';

/// The notice that opens an end-to-end encrypted DM, WhatsApp's arrangement: a
/// centred, soft, system-style block with a lock and one sentence, and the
/// whole block opens the safety number page. It is a transcript row, not
/// chrome, so it scrolls away with the start of the conversation.
class E2eeChatNotice extends StatelessWidget {
  const E2eeChatNotice({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final text = AppLocalizations.of(context).e2eeChatNotice;
    final ink = theme.inkSoft;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: FocusableTap(
          onTap: onTap,
          semanticLabel: text,
          radius: 14,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  theme.ink.withValues(alpha: 0.07),
                  theme.background,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: Icon(CupertinoIcons.lock_fill, size: 12, color: ink),
                      ),
                    ),
                    TextSpan(text: text),
                  ],
                ),
                textAlign: TextAlign.center,
                style: theme.bodySoft.copyWith(
                  fontSize: 12.5,
                  height: 1.3,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
