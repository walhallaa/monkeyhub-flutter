import 'package:flutter/cupertino.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/theme_scope.dart';
import 'adaptive_sheet.dart';
import 'sheet_kit.dart';
import '../l10n/text_case.dart';

/// What the link sheet resolved to: a URL to apply, or an instruction to
/// remove the existing link. A dismissed sheet returns null — change nothing.
class LinkInputResult {
  const LinkInputResult.apply(String this.url) : removed = false;
  const LinkInputResult.remove()
      : url = null,
        removed = true;

  final String? url;
  final bool removed;
}

/// Asks for the URL a selected stretch of composer text should carry.
/// Pre-filled (with a REMOVE option) when the selection already sits inside a
/// link span, so "edit the link" and "add a link" are one gesture.
Future<LinkInputResult?> showLinkInputSheet(
  BuildContext context, {
  String? initialUrl,
  bool selectionNote = true,
}) =>
    showAdaptiveSheet<LinkInputResult>(
      context,
      builder: (_) => _LinkInputSheet(
        initialUrl: initialUrl,
        selectionNote: selectionNote,
      ),
    );

class _LinkInputSheet extends StatefulWidget {
  const _LinkInputSheet({this.initialUrl, this.selectionNote = true});
  final String? initialUrl;

  /// The "selected text will open this address" line, which only means
  /// something to the composer's link-a-selection. A highlight's link has no
  /// selection, so its caller turns it off.
  final bool selectionNote;

  @override
  State<_LinkInputSheet> createState() => _LinkInputSheetState();
}

class _LinkInputSheetState extends State<_LinkInputSheet> {
  late final TextEditingController _url =
      TextEditingController(text: widget.initialUrl ?? '');

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _apply() {
    var u = _url.text.trim();
    if (u.isEmpty) return;
    // A bare "example.com" is what people type; the scheme is what the
    // opener (and the server's validator) needs. Never guess http — an
    // upgrade-refusing site can say so itself with a redirect.
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://$u';
    }
    Navigator.of(context).pop(LinkInputResult.apply(u));
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    // An iOS edit sheet: × on the left, the title, a ✓ on the right that
    // applies — and the field, autofocused, as a filled rounded box. Removing
    // an existing link is the one other thing to do here, as a red button.
    // Rebuilt as the field changes, so the ✓ lights the moment there is a
    // link to apply. The field keeps its state: same place in the tree.
    return ListenableBuilder(
      listenable: _url,
      builder: (context, _) => _frame(context, theme, l10n),
    );
  }

  Widget _frame(BuildContext context, AppTheme theme, AppLocalizations l10n) {
    return SheetFrame(
      title: sentenceCaseOf(context, l10n.linkInputSheetTitle),
      confirm: SheetConfirm(
        label: l10n.linkInputSheetApplyLabel,
        onTap: _url.text.trim().isEmpty ? null : _apply,
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTextField(
            controller: _url,
            hint: l10n.linkInputSheetHint,
            leadingIcon: CupertinoIcons.link,
            fill: sheetGroupFill(theme),
            autofocus: true,
            keyboardType: TextInputType.url,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _apply(),
          ),
          if (widget.selectionNote)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                l10n.linkInputSheetApplySub,
                style: theme.caption.copyWith(fontSize: 13, color: theme.inkMuted),
              ),
            ),
          if (widget.initialUrl != null) ...[
            const SizedBox(height: 18),
            SheetActionButton(
              label: l10n.linkInputSheetRemoveLabel,
              tonal: true,
              destructive: true,
              onTap: () =>
                  Navigator.of(context).pop(const LinkInputResult.remove()),
            ),
          ],
        ],
      ),
    );
  }
}
