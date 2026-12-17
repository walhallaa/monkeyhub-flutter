import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/theme_scope.dart';
import '../widgets/glass_buttons.dart';
import '../widgets/search_field.dart';
import 'viewer_controller.dart';

/// The file viewer's find bar: field, "3 of 17", previous / next, Cancel.
///
/// Safari's and Preview's shape. The field is the app's one [SearchField];
/// matching and highlighting are the body's ([ViewerFind]), this only types,
/// counts and steps. Typing is debounced so a 300-page PDF is not searched
/// once per keystroke; Enter is "next", the way every desktop find bar works.
class ViewerFindBar extends StatefulWidget {
  const ViewerFindBar({
    super.key,
    required this.find,
    required this.onClose,
  });

  final ViewerFind find;
  final VoidCallback onClose;

  @override
  State<ViewerFindBar> createState() => _ViewerFindBarState();
}

class _ViewerFindBarState extends State<ViewerFindBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) widget.find.search(value.trim());
    });
  }

  void _submitted(String value) {
    // Enter before the debounce fired searches now; after, it steps.
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      widget.find.search(value.trim());
      return;
    }
    widget.find.next();
    _focus.requestFocus();
  }

  void _close() {
    _debounce?.cancel();
    widget.find.clear();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: SearchField(
            controller: _text,
            focusNode: _focus,
            hintText: l10n.fileViewerFindHint,
            onChanged: _changed,
            onSubmitted: _submitted,
            autofocus: true,
            compact: true,
            onCancel: _close,
          ),
        ),
        ValueListenableBuilder<FindStatus>(
          valueListenable: widget.find.status,
          builder: (context, s, _) {
            final query = _text.text.trim();
            final String? label;
            if (query.isEmpty) {
              label = null;
            } else if (s.total == 0) {
              label = s.busy ? null : l10n.fileViewerFindNone;
            } else {
              label = l10n.fileViewerFindCount(s.current, s.total);
            }
            final has = s.total > 0;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (label != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Text(
                      label,
                      style: theme.caption.copyWith(
                        color: theme.inkMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                GlassIconButton(
                  icon: CupertinoIcons.chevron_up,
                  semanticLabel: l10n.fileViewerFindPrevious,
                  onTap: has ? widget.find.previous : null,
                ),
                const SizedBox(width: 4),
                GlassIconButton(
                  icon: CupertinoIcons.chevron_down,
                  semanticLabel: l10n.fileViewerFindNext,
                  onTap: has ? widget.find.next : null,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
