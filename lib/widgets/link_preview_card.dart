import 'dart:typed_data' show Uint8List;

import 'package:flutter/cupertino.dart' show CupertinoIcons;

import 'package:flutter/material.dart';

import '../keyboard/focusable_tap.dart';
import 'spring_press.dart';
import '../l10n/generated/app_localizations.dart';
import '../services/link_preview_service.dart';
import '../theme/app_theme.dart';
import '../theme/theme_scope.dart';
import 'attachment_bubble_frame.dart';
import '../backend/chat_api.dart';
import 'remote_image.dart';
import '../l10n/text_case.dart';

/// Premium OG-card preview for a single URL.
///
/// Three layout modes, chosen automatically from the fetched metadata:
///
///  * **hero** — full-bleed image at the top, theme-tinted seam, then a
///    typographic info panel (site dot + caps tag, display title, soft
///    description, mono domain with chevron). Used when [LinkPreview.imageUrl]
///    is present and the fetch returned rich content.
///  * **compact** — a small link glyph on the left and the same
///    info column on the right. Used when no image exists but title /
///    description came back.
///  * **bare** — minimal pill with `link` glyph, domain, and chevron.
///    Used when the fetch failed or yielded nothing.
///
/// The card adapts to whether it lives **inside** a text bubble (under
/// existing message text — [insideBubble] = true) or stands on its own as
/// the entire bubble surface ([insideBubble] = false). When standalone the
/// image bleeds edge-to-edge into the bubble's corners; when inline a
/// rounded surface separates it from the text above.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({
    super.key,
    required this.preview,
    required this.api,
    required this.isMine,
    required this.onTap,
    this.imageStorageId,
    this.imageBytes,
    this.insideBubble = true,
    this.borderRadius,
  });

  /// What the SENDER shipped with the message. The card never fetches the
  /// linked site: doing so from every recipient's device would hand that site
  /// each reader's IP address.
  final LinkPreview preview;
  final ChatApi api;

  /// The picture the sender uploaded with the message (its poster file), or
  /// null for a card without one.
  final String? imageStorageId;

  /// The picture as local bytes, for a preview not uploaded yet (a composer
  /// showing what will be posted). Wins over [imageStorageId].
  final Uint8List? imageBytes;
  final bool isMine;
  final void Function(String url) onTap;

  /// Whether this card sits *inside* an outer bubble decoration (true) or
  /// *is* the bubble surface (false). Affects padding/seam/rounding.
  final bool insideBubble;

  /// When [insideBubble] is false, the card uses this radius to match its
  /// enclosing bubble. Defaults to the theme's [AppTheme.radiusLg].
  final BorderRadius? borderRadius;

  String get _domain {
    try {
      final host = Uri.parse(preview.url).host;
      return host.startsWith('www.') ? host.substring(4) : host;
    } catch (_) {
      return preview.url;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final radius =
        borderRadius ??
        BorderRadius.circular(
          insideBubble ? theme.radiusMd : theme.radiusLg,
        );
    final hasImage = imageBytes != null ||
        (imageStorageId != null && imageStorageId!.isNotEmpty);
    final hasContent = preview.hasContent;

    final card = ClipRRect(
      borderRadius: radius,
      child: hasContent
          ? hasImage
                ? _HeroLayout(
                    theme: theme,
                    preview: preview,
                    api: api,
                    imageStorageId: imageStorageId,
                    imageBytes: imageBytes,
                    domain: _domain,
                    isMine: isMine,
                    insideBubble: insideBubble,
                  )
                : _CompactLayout(
                    theme: theme,
                    preview: preview,
                    domain: _domain,
                    isMine: isMine,
                  )
          : _BareLayout(
              theme: theme,
              domain: _domain,
              isMine: isMine,
              failed: false,
            ),
    );

    // Keyboard reach, the hand cursor and the hover fill, hugging the card
    // itself rather than the breathing room around it inside a bubble. The
    // GestureDetector below still owns the pointer.
    final focusable = FocusableTap(
      onTap: () => onTap(preview.url),
      radius: radius.topLeft.x,
      hover: HoverEffect.tint,
      child: card,
    );
    final outer = insideBubble
        ? Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
            child: focusable,
          )
        : focusable;

    return SpringPress.passive(
      scale: 0.985,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(preview.url),
        child: outer,
      ),
    );
  }
}

/// Hero layout: full-bleed image, theme seam, info panel with strong type.
class _HeroLayout extends StatelessWidget {
  const _HeroLayout({
    required this.theme,
    required this.preview,
    required this.api,
    required this.imageStorageId,
    required this.imageBytes,
    required this.domain,
    required this.isMine,
    required this.insideBubble,
  });

  final AppTheme theme;
  final LinkPreview preview;
  final ChatApi api;
  final String? imageStorageId;
  final Uint8List? imageBytes;
  final String domain;
  final bool isMine;
  final bool insideBubble;

  @override
  Widget build(BuildContext context) {
    final tone = _CardTones.of(theme, isMine, insideBubble);

    return AttachmentBubbleFrame(
      theme: theme,
      radius: BorderRadius.circular(
        insideBubble ? theme.radiusMd : theme.radiusLg,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 1.91,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _HeroImage(
                  storageId: imageStorageId,
                  bytes: imageBytes,
                  api: api,
                  tone: tone,
                ),
                // Subtle gradient at the bottom of the image so the seam
                // melts into the info panel rather than slicing.
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          tone.surface.withValues(alpha: 0),
                          tone.surface.withValues(alpha: 0.55),
                        ],
                        stops: const [0.75, 1],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // The same fine divider as the other attachment cards.
          Container(height: 1, color: tone.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: _InfoBlock(
              theme: theme,
              preview: preview,
              domain: domain,
              tone: tone,
              dense: false,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroImage extends StatelessWidget {
  const _HeroImage({
    required this.storageId,
    required this.bytes,
    required this.api,
    required this.tone,
  });

  final String? storageId;
  final Uint8List? bytes;
  final ChatApi api;
  final _CardTones tone;

  @override
  Widget build(BuildContext context) {
    // The sender's own upload, through the same file path as every other
    // picture in the chat: cached, decode-capped, never a third-party fetch.
    final local = bytes;
    if (local != null) {
      return ColoredBox(
        color: tone.surface,
        child: Image.memory(local, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    return ColoredBox(
      color: tone.surface,
      child: RemoteImage(
        storageId: storageId!,
        api: api,
        fit: BoxFit.cover,
        quiet: true,
        decodeWidth: (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round(),
      ),
    );
  }
}

/// Compact metadata card, used when the page has no preview image.
class _CompactLayout extends StatelessWidget {
  const _CompactLayout({
    required this.theme,
    required this.preview,
    required this.domain,
    required this.isMine,
  });

  final AppTheme theme;
  final LinkPreview preview;
  final String domain;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final tone = _CardTones.of(theme, isMine, true);
    return AttachmentBubbleFrame(
      theme: theme,
      radius: BorderRadius.circular(theme.radiusMd),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              CupertinoIcons.link,
              size: 20,
              color: attachmentActionInk(theme),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _InfoBlock(
              theme: theme,
              preview: preview,
              domain: domain,
              tone: tone,
              dense: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bare layout: pill with link glyph, domain, chevron — used when the
/// fetch fails or yields nothing. Stays elegant, doesn't pretend to know
/// more than it does.
class _BareLayout extends StatelessWidget {
  const _BareLayout({
    required this.theme,
    required this.domain,
    required this.isMine,
    required this.failed,
  });

  final AppTheme theme;
  final String domain;
  final bool isMine;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final tone = _CardTones.of(theme, isMine, true);
    return AttachmentBubbleFrame(
      theme: theme,
      radius: BorderRadius.circular(theme.radiusMd),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Icon(
            CupertinoIcons.link,
            size: 20,
            color: attachmentActionInk(theme),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sentenceCaseOf(
                    context,
                    AppLocalizations.of(context).linkPreviewCardLinkLabel,
                  ),
                  style: theme.bodySoft.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tone.inkMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  domain,
                  style: theme.body.copyWith(color: tone.ink, height: 1.2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            CupertinoIcons.arrow_up_right,
            size: 15,
            color: attachmentActionInk(theme),
          ),
        ],
      ),
    );
  }
}

/// Shared metadata column: SITE NAME pill, title, description, footer with
/// domain + chevron. Used by hero and compact layouts.
class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.theme,
    required this.preview,
    required this.domain,
    required this.tone,
    required this.dense,
  });

  final AppTheme theme;
  final LinkPreview preview;
  final String domain;
  final _CardTones tone;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final title = preview.title?.trim();
    final desc = preview.description?.trim();
    // As the site writes itself, not shouted: an uppercased tag was the old
    // letter-spaced chrome, and Dart's toUpperCase mangles Turkish İ/ı.
    final siteTag = preview.siteName ?? domain;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Site-name row: an accent dot and the name at meta size.
        Row(
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: theme.accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                siteTag,
                style: theme.bodySoft.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tone.inkMuted,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (title != null && title.isNotEmpty) ...[
          SizedBox(height: dense ? 4 : 6),
          Text(
            title,
            style: theme.bodyEmph.copyWith(
              color: tone.ink,
              height: 1.22,
              fontSize: 15,
            ),
            maxLines: dense ? 1 : 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        if (!dense && desc != null && desc.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            desc,
            style: theme.bodySoft.copyWith(
              color: tone.inkMuted,
              height: 1.32,
              fontSize: 13,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        SizedBox(height: dense ? 6 : 10),
        Row(
          children: [
            Flexible(
              child: Text(
                domain,
                style: theme.bodySoft.copyWith(
                  fontSize: 13,
                  color: tone.inkSoft,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Icon(CupertinoIcons.arrow_up_right, size: 13, color: theme.accent),
          ],
        ),
      ],
    );
  }
}

/// Tone palette derived per-render from the active theme + ownership
/// (mine/theirs) + position (inside-bubble vs standalone). Centralized so
/// each layout doesn't reinvent its own opacity math.
class _CardTones {
  const _CardTones({
    required this.surface,
    required this.border,
    required this.ink,
    required this.inkSoft,
    required this.inkMuted,
  });

  final Color surface;
  final Color border;
  final Color ink;
  final Color inkSoft;
  final Color inkMuted;

  /// Row alignment communicates ownership. The surface and edge share the
  /// palette used by poll, list, event and map bubbles.
  factory _CardTones.of(AppTheme theme, bool isMine, bool insideBubble) {
    return _CardTones(
      surface: attachmentBubbleFill(theme),
      border: attachmentEdge(theme),
      ink: theme.ink,
      inkSoft: attachmentSecondaryInk(theme),
      inkMuted: attachmentSecondaryInk(theme),
    );
  }
}
