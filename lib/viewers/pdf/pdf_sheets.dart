import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../keyboard/focusable_tap.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/theme_scope.dart';
import '../../widgets/password_field.dart';
import '../../widgets/sheet_kit.dart';
import 'pdf_outline.dart';

/// Asks for a PDF's password. Pops the typed password, or null when the
/// sheet is dismissed. [wrong] shows the "not right" banner after a failed
/// attempt (pdfrx calls its password provider again until it gets a valid
/// one or null).
class PdfPasswordSheet extends StatefulWidget {
  const PdfPasswordSheet({super.key, required this.wrong});

  final bool wrong;

  @override
  State<PdfPasswordSheet> createState() => _PdfPasswordSheetState();
}

class _PdfPasswordSheetState extends State<PdfPasswordSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    if (_text.text.isEmpty) return;
    Navigator.of(context).pop(_text.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    return SheetFrame(
      title: l10n.fileViewerPdfPasswordTitle,
      footer: SheetActionButton(
        label: l10n.fileViewerPdfPasswordOpen,
        onTap: _submit,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.fileViewerPdfPasswordBody,
            textAlign: TextAlign.center,
            style: theme.bodySoft.copyWith(color: theme.inkMuted),
          ),
          const SizedBox(height: 18),
          PasswordField(
            controller: _text,
            hint: l10n.fileViewerPdfPasswordHint,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          if (widget.wrong) ...[
            const SizedBox(height: 10),
            FormErrorBanner(l10n.fileViewerPdfPasswordWrong),
          ],
        ],
      ),
    );
  }
}

/// The table of contents: the nested outline as an indented list, a chevron
/// folds a section, a tap on the row jumps there. Pops the chosen
/// destination.
class PdfOutlineSheet extends StatefulWidget {
  const PdfOutlineSheet({super.key, required this.outline});

  final List<PdfOutlineNode> outline;

  @override
  State<PdfOutlineSheet> createState() => _PdfOutlineSheetState();
}

class _PdfOutlineSheetState extends State<PdfOutlineSheet> {
  final _expanded = <String>{};

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final rows = flattenOutline(widget.outline, _expanded);
    return SheetFrame(
      title: AppLocalizations.of(context).fileViewerPdfContents,
      maxHeightFraction: 0.9,
      scrollsUnderInset: true,
      padding: EdgeInsets.zero,
      child: ListView.builder(
        physics: SheetPullPhysics.of(context),
        padding: sheetListPadding(context),
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final row = rows[i];
          final dest = row.node.dest;
          return FocusableTap(
            onTap: dest == null ? () {} : () => Navigator.of(context).pop(dest),
            radius: 10,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16.0 + row.depth * 18, 0, 8, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          row.node.title.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: (row.depth == 0 ? theme.bodyEmph : theme.body)
                              .copyWith(color: theme.ink),
                        ),
                      ),
                    ),
                    if (dest != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          '${dest.pageNumber}',
                          style: theme.caption.copyWith(color: theme.inkMuted),
                        ),
                      ),
                    if (row.hasChildren)
                      FocusableTap(
                        onTap: () => setState(() {
                          if (!_expanded.remove(row.path)) {
                            _expanded.add(row.path);
                          }
                        }),
                        radius: 22,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            row.expanded
                                ? CupertinoIcons.chevron_down
                                : CupertinoIcons.chevron_right,
                            size: 15,
                            color: theme.inkMuted,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Every page as a thumbnail in a lazy grid, the current one ringed in the
/// accent. Pops the tapped page number. Thumbnails render through pdfrx's
/// [PdfPageView] only when scrolled near, so a 500-page file costs a screenful.
class PdfThumbnailsSheet extends StatelessWidget {
  const PdfThumbnailsSheet({
    super.key,
    required this.document,
    required this.current,
  });

  final PdfDocument document;
  final int current;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final pages = document.pages;
    return SheetFrame(
      title: l10n.fileViewerPdfPages,
      maxHeightFraction: 0.9,
      scrollsUnderInset: true,
      padding: EdgeInsets.zero,
      child: GridView.builder(
        physics: SheetPullPhysics.of(context),
        padding: sheetListPadding(context).copyWith(left: 16, right: 16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 130,
          mainAxisSpacing: 14,
          crossAxisSpacing: 12,
          childAspectRatio: 0.62,
        ),
        itemCount: pages.length,
        itemBuilder: (context, i) {
          final n = i + 1;
          final selected = n == current;
          return Semantics(
            label: l10n.fileViewerPdfPageLabel(n),
            button: true,
            child: FocusableTap(
              onTap: () => Navigator.of(context).pop(n),
              radius: 8,
              child: Column(
                children: [
                  Expanded(
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: selected
                            ? Border.all(color: theme.accent, width: 2.5)
                            : Border.all(color: theme.divider, width: 0.5),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: PdfPageView(
                          document: document,
                          pageNumber: n,
                          maximumDpi: 96,
                          backgroundColor: theme.surfaceSunken,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$n',
                    style: theme.caption.copyWith(
                      color: selected ? theme.accent : theme.inkMuted,
                      fontWeight: selected ? FontWeight.w700 : null,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
