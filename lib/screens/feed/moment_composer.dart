import 'dart:async' show Timer;
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraLensDirection;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../backend/chat_api.dart';
import '../../backend/feed_api.dart';
import '../../data/feed_store.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../media/file_meta.dart';
import '../../media/image_raster.dart';
import '../../media/photo_picking.dart';
import '../../media/upload_service.dart';
import '../../media/video_poster.dart';
import '../../media/video_shrink.dart';
import '../../media/web_video_poster.dart';
import '../../models/moment.dart';
import '../../services/link_preview_service.dart';
import '../../theme/theme_scope.dart';
import '../../widgets/adaptive_sheet.dart';
import '../../widgets/app_spinner.dart';
import '../../widgets/ios_kit.dart';
import '../../widgets/link_input_sheet.dart';
import '../../widgets/link_preview_card.dart';
import '../../widgets/meta_text.dart';
import '../../widgets/photo_chrome.dart' show MediaOverlayChip, MediaPlayDisc;
import '../../widgets/sheet_kit.dart';
import '../camera_editor_screen.dart';
import '../camera_screen.dart';
import '../../l10n/text_case.dart';
import '../../backend/server_limits.dart';

/// Composes a HIGHLIGHT: a picture or a video, and a few words about it.
///
/// Points live in `point_composer.dart` and are a different act entirely — a
/// sentence about something that happened, with the photo optional. Merging
/// them into one sheet made highlights feel like they needed a score and points
/// feel like they needed a camera, and neither is true. They still write the
/// same row; only the composing is separate, which is where it matters.
///
/// Returns true when something was published, so the caller can react.
Future<bool> showMomentComposer(
  BuildContext context, {
  required ChatApi api,
  required FeedApi feedApi,
  required String userId,
}) async {
  final posted = await showAdaptiveSheet<bool>(
    context,
    builder: (_) => _MomentComposer(api: api, feedApi: feedApi, userId: userId),
  );
  return posted == true;
}

class _MomentComposer extends StatefulWidget {
  const _MomentComposer({
    required this.api,
    required this.feedApi,
    required this.userId,
  });

  final ChatApi api;
  final FeedApi feedApi;
  final String userId;

  @override
  State<_MomentComposer> createState() => _MomentComposerState();
}

class _MomentComposerState extends State<_MomentComposer> {
  final _caption = TextEditingController();
  CroppedImage? _image;

  /// The bytes the crop was made FROM.
  ///
  /// Re-editing has to start from the original, not from the previous export:
  /// cropping a crop re-encodes a JPEG that was already re-encoded, and three
  /// passes of that is visibly mushy. Costs one extra buffer for the life of
  /// the sheet, which is the same order as the picked photo itself.
  Uint8List? _imageSource;
  bool _sourceMirrored = false;

  /// A picked video, held as bytes with its poster frame. Mutually exclusive
  /// with [_image] — a moment carries one piece of media, not a gallery.
  ({Uint8List bytes, Uint8List? poster, String name, String contentType})?
  _video;
  bool _busy = false;
  String? _errorCode;

  /// A server limit's own wording, shown when [_errorCode] is 'LIMIT'.
  String? _limitText;

  /// The link this highlight carries, with the preview built on THIS device
  /// (viewers draw what is posted; they never fetch the page). Set from
  /// "Add link", or adopted from the first url typed or pasted into the
  /// caption, the way iMessage picks one up.
  LinkPreview? _link;

  /// The preview's picture, already shrunk for the wire. Posted as the
  /// moment's poster, so not with a video (whose poster is its frame).
  CroppedImage? _linkImage;
  bool _linkLoading = false;

  /// Bumped by every attach and removal, so a slow fetch for a link that has
  /// since been replaced or removed lands on nothing.
  int _linkGen = 0;

  /// A url the author removed: the caption must not adopt it straight back.
  String? _dismissedUrl;
  Timer? _linkDebounce;

  /// Matches `MAX_CAPTION` in backend/convex/feed.ts. Duplicated rather than
  /// shared because this repo has no Dart↔TypeScript constants mechanism —
  /// error codes are literals on both sides too.
  static const _maxCaption = 280;

  @override
  void initState() {
    super.initState();
    _caption.addListener(_onTyped);
  }

  @override
  void dispose() {
    _linkDebounce?.cancel();
    _caption.removeListener(_onTyped);
    _caption.dispose();
    super.dispose();
  }

  void _onTyped() {
    // Only the counter and the enabled-ness of Post depend on this, so rebuild
    // rather than tracking a finer-grained listenable for two glyphs.
    setState(() {});
    // A url in the caption becomes the link once typing pauses: a paste is
    // adopted at once, a url typed by hand is not fetched letter by letter.
    if (_link != null) return;
    _linkDebounce?.cancel();
    _linkDebounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted || _link != null) return;
      final urls = UrlDetector.extract(_caption.text);
      final url = urls.isEmpty ? null : urls.first;
      if (url != null && url != _dismissedUrl) _attachLink(url);
    });
  }

  bool get _canPost =>
      !_busy &&
      !_linkLoading &&
      (_image != null ||
          _video != null ||
          _link != null ||
          _caption.text.trim().isNotEmpty);

  /// Shows [url] at once as a bare card and fills it in when the preview
  /// arrives. A page that answers with nothing keeps the bare card: the link
  /// still posts, and viewers get the domain.
  Future<void> _attachLink(String url) async {
    final gen = ++_linkGen;
    setState(() {
      _link = LinkPreview(url: url);
      _linkImage = null;
      _linkLoading = true;
      if (_errorCode == 'BAD_LINK') _errorCode = null;
    });
    final built = await LinkPreviewService.instance.buildForSend(
      url,
      budget: const Duration(seconds: 6),
    );
    if (!mounted || gen != _linkGen) return;
    setState(() {
      _link = built?.preview ?? LinkPreview(url: url);
      _linkImage = built?.image;
      _linkLoading = false;
    });
  }

  void _removeLink() {
    _linkGen++;
    setState(() {
      _dismissedUrl = _link?.url;
      _link = null;
      _linkImage = null;
      _linkLoading = false;
    });
  }

  Future<void> _askLink() async {
    final result = await showLinkInputSheet(
      context,
      initialUrl: _link?.url,
      selectionNote: false,
    );
    if (!mounted || result == null) return;
    final url = result.url;
    if (result.removed || url == null) {
      _removeLink();
    } else if (url != _link?.url) {
      _attachLink(url);
    }
  }

  Future<void> _capture() async {
    // Resolved before the first await: everything below crosses an async gap,
    // and `AppLocalizations.of` after one is the lint this repo treats as an
    // error.
    final l10n = AppLocalizations.of(context);
    // Raise the scrim BEFORE the picker: `ImagePicker.pickImage` with
    // `imageQuality` re-encodes the asset AFTER the native sheet has already
    // dismissed, which for a 12MP HEIC is seconds of the user staring at an
    // apparently unchanged screen.
    setState(() => _busy = true);
    try {
      // Captured out of the review closure so re-editing can start from the
      // ORIGINAL frame rather than the JPEG the editor exported. Cropping an
      // export re-encodes an already-re-encoded JPEG, and two or three passes
      // of that is visibly mushy.
      Uint8List? rawFrame;
      var rawMirrored = false;
      final result = await CameraScreen.open<EditorSend>(
        context,
        initialLens: CameraLensDirection.back,
        // One camera for both: a highlight is a photo or a clip, and the
        // PHOTO/VIDEO switch plus the recents strip (which follows the mode)
        // is where that choice belongs, not three tiles on this sheet.
        allowVideo: true,
        review: (context, photo) async {
          rawFrame = photo.bytes;
          rawMirrored = photo.mirrored;
          final outcome = await CameraEditorScreen.open(
            context,
            source: photo.bytes,
            // The camera route is still mounted underneath — that is the whole
            // contract of `CameraScreen.review` — so RETAKE can restore the
            // live preview instead of unwinding to this sheet.
            canRetake: true,
            mirrored: photo.mirrored,
            overCamera: true,
            allowDrawing: false,
            allowViewOnce: false,
            confirmLabel: l10n.imageCropScreenDefaultConfirmLabel,
            busyLabel: l10n.imageCropScreenSavingButton,
          );
          return switch (outcome) {
            EditorRetake() => const ReviewRetake<EditorSend>(),
            // Never popped here: this flow keeps one photo, so the editor
            // offers no "add from library".
            EditorAddFromLibrary() => const ReviewRetake<EditorSend>(),
            final EditorSend send => ReviewDone(send),
            // Only the chat gallery's preview keeps; never popped here.
            EditorKeep() || null => const ReviewDone<EditorSend>(null),
          };
        },
      );
      if (!mounted) return;
      switch (result) {
        case CameraReviewed(:final value):
          if (value != null) {
            setState(() {
              _image = value.image;
              _imageSource = rawFrame ?? value.image.bytes;
              _sourceMirrored = rawFrame != null && rawMirrored;
              _video = null;
            });
          }
        case CameraRecorded(:final video):
          // A clip just recorded, or one picked from the recents strip in
          // VIDEO mode. No review in between, as in chat: the sender has just
          // watched it.
          final path = video.path;
          final bytes = video.bytes;
          if (path != null) {
            await _takeVideoFile(
              path,
              poster: video.posterBytes,
              owned: video.recorded,
            );
          } else if (bytes != null) {
            await _takeVideoBytes(
              bytes,
              contentType: 'video/mp4',
              name: 'video.mp4',
              poster: video.posterBytes,
            );
          }
        case CameraPickLibrary():
          // The strip's "all photos": one picker that shows both, whichever
          // mode asked for it.
          await _pickFromLibrary();
        case CameraUnavailable():
          // No in-app camera (web, or a denied permission). The system camera
          // is still a way through.
          // macOS and Linux have no system camera behind image_picker: it throws
          // an UnimplementedError rather than a PlatformException, which must
          // not escape as an unhandled error with no word to the user.
          try {
            final picked = await pickPhoto(source: ImageSource.camera);
            await _cropInto(await picked.file?.readAsBytes());
          } catch (_) {
            if (mounted) setState(() => _errorCode = 'PICK_FAILED');
          }
        case null:
          break; // backed out
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// One picker for photos and videos alike. A photo goes on to the cropper;
  /// a video is taken as it is (shrunk first when it is over the cap).
  Future<void> _pickFromLibrary() async {
    // The `pickerImageQuality` [pickPhotoOrVideo] passes also normalizes EXIF
    // orientation on Android, which the crop screen relies on — it does not
    // read the orientation tag itself.
    final pick = await pickPhotoOrVideo();
    // Down the composer's own error line rather than a snackbar: that is where
    // every other failure on this screen already goes, and a refusal that said
    // nothing would look like a picture the composer had rejected.
    if (pick.unreadable) {
      if (mounted) setState(() => _errorCode = 'PICK_FAILED');
      return;
    }
    final picked = pick.file;
    if (picked == null || !mounted) return;
    if (!isVideoFile(picked)) {
      await _cropInto(await picked.readAsBytes());
      return;
    }
    setState(() => _busy = true);
    try {
      if (kIsWeb) {
        // `XFile.path` is a `blob:` URL on web, with no file behind it.
        final bytes = await picked.readAsBytes().timeout(
          const Duration(seconds: 60),
        );
        final declared = picked.mimeType;
        await _takeVideoBytes(
          bytes,
          contentType: declared != null && declared.startsWith('video/')
              ? declared
              : videoContentTypeFor(picked.name),
          name: picked.name,
        );
      } else {
        await _takeVideoFile(picked.path);
      }
    } catch (_) {
      // A read that timed out or a sandbox refusal: say so instead of
      // surfacing an unhandled error behind a cleared spinner.
      if (mounted) setState(() => _errorCode = 'PICK_FAILED');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Takes the video at [path] (a real file: never call this on web).
  ///
  /// Over the upload cap it is re-encoded to fit, without asking: a highlight
  /// has nothing else its author could post instead, and refusing a clip the
  /// phone itself just recorded would be a dead end. Only when it cannot be
  /// made to fit (too long, or no encoder here) is it refused. [owned] files
  /// (a recording) are deleted once read.
  Future<void> _takeVideoFile(
    String path, {
    Uint8List? poster,
    bool owned = false,
  }) async {
    String? shrunk;
    try {
      final size = await File(path).length();
      var source = path;
      if (size > kMaxFileUploadBytes) {
        shrunk = await VideoShrink.shrink(path);
        if (shrunk == null) {
          if (mounted) setState(() => _errorCode = 'TOO_BIG');
          return;
        }
        source = shrunk;
      }
      // From the original: same picture, and the extractor has the original.
      final still =
          poster ?? (kIsWeb ? null : await VideoPoster.extract(path));
      final bytes = await File(source).readAsBytes();
      if (!mounted) return;
      setState(() {
        _video = (
          bytes: bytes,
          poster: still,
          name: source.split('/').last,
          contentType: videoContentTypeFor(source),
        );
        _image = null;
        _imageSource = null;
        _errorCode = null;
      });
    } catch (_) {
      if (mounted) setState(() => _errorCode = 'PICK_FAILED');
    } finally {
      for (final p in [?shrunk, if (owned) path]) {
        try {
          await File(p).delete();
        } catch (_) {}
      }
    }
  }

  /// Takes a video that only exists as bytes: anything picked or recorded in
  /// a browser. The browser draws its own poster when none came with it, so
  /// a web highlight has a picture to open, like everyone else's.
  Future<void> _takeVideoBytes(
    Uint8List bytes, {
    required String contentType,
    required String name,
    Uint8List? poster,
  }) async {
    if (bytes.length > kMaxFileUploadBytes) {
      // Refused at PICK time rather than at upload time on purpose: past the
      // repository's retained-bytes cap a failed send has no bytes left to
      // retry from, which is a dead end. No encoder in a browser to shrink it.
      if (mounted) setState(() => _errorCode = 'TOO_BIG');
      return;
    }
    final still = poster ?? await WebVideoPoster.fromBytes(bytes, contentType);
    if (!mounted) return;
    setState(() {
      _video = (
        bytes: bytes,
        poster: still,
        name: name,
        contentType: contentType,
      );
      _image = null;
      _imageSource = null;
      _errorCode = null;
    });
  }

  /// Opens the same editor chat uses — a crop rect you drag by its edges and
  /// corners, not a fixed window with the picture sliding underneath it.
  Future<void> _cropInto(Uint8List? source, {bool mirrored = false}) async {
    if (source == null || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final outcome = await CameraEditorScreen.open(
      context,
      source: source,
      mirrored: mirrored,
      // Nothing underneath to retake — this is a library pick or the system
      // camera, both of which have already gone away by now.
      allowDrawing: false,
      allowViewOnce: false,
      confirmLabel: l10n.imageCropScreenDefaultConfirmLabel,
      busyLabel: l10n.imageCropScreenSavingButton,
    );
    if (!mounted || outcome is! EditorSend) return;
    setState(() {
      _image = outcome.image;
      _imageSource = source;
      _sourceMirrored = mirrored;
      _video = null;
    });
  }

  /// Re-opens the cropper on the ORIGINAL bytes.
  ///
  /// Backing out of the crop screen used to drop you back here with no way to
  /// return to it short of picking the photo again — which is exactly the
  /// moment you have just changed your mind twice and are least willing to.
  Future<void> _editImage() async {
    final source = _imageSource;
    if (source == null) return;
    await _cropInto(source, mirrored: _sourceMirrored);
  }

  Future<void> _post() async {
    if (!_canPost) return;
    setState(() {
      _busy = true;
      _errorCode = null;
    });
    // Captured before the first await: using `context` after one to read
    // localizations or pop is the async-gap trap this codebase guards
    // everywhere.
    final navigator = Navigator.of(context);
    try {
      final uploader = UploadService(widget.api);
      String? storageId;
      String? posterId;
      var kind = MomentMedia.none;

      final image = _image;
      final video = _video;
      if (image != null) {
        storageId = await uploader.uploadFile(
          bytes: image.bytes,
          contentType: image.contentType,
          // Arms the upload's stall watchdog (native only).
          onProgress: (_, _) {},
        );
        kind = MomentMedia.image;
      } else if (video != null) {
        // Poster first, best-effort: if it fails the video still sends and the
        // card falls back to the play glyph, which is the same outcome web and
        // desktop get permanently.
        final posterBytes = video.poster;
        if (posterBytes != null) {
          try {
            posterId = await uploader.uploadFile(
              bytes: posterBytes,
              contentType: 'image/jpeg',
              onProgress: (_, _) {},
            );
          } catch (_) {
            /* the glyph is a fine fallback */
          }
        }
        storageId = await uploader.uploadFile(
          bytes: video.bytes,
          contentType: video.contentType,
          onProgress: (_, _) {},
        );
        kind = MomentMedia.video;
      }
      // The link's picture rides as the poster on a photo or words-only
      // highlight, as a message's preview picture does. Best-effort: a card
      // without it is still the link.
      final link = _link;
      final linkImage = _linkImage;
      if (link != null && linkImage != null && video == null) {
        try {
          posterId = await uploader.uploadFile(
            bytes: linkImage.bytes,
            contentType: linkImage.contentType,
            onProgress: (_, _) {},
          );
        } catch (_) {
          /* the card falls back to its picture-less layout */
        }
      }
      await widget.feedApi.post(
        userId: widget.userId,
        // The AUTHOR's local day — the server cannot derive it, and assuming
        // UTC would file an evening moment under tomorrow for half the world.
        dayKey: FeedStore.instance.dayKey,
        caption: _caption.text.trim().isEmpty ? null : _caption.text.trim(),
        mediaStorageId: storageId,
        posterStorageId: posterId,
        mediaKind: kind,
        link: link,
      );
      if (!mounted) return;
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      // Convex wraps thrown errors in a longer server string, so these are
      // matched by substring — equality never works here.
      final s = e.toString();
      _limitText = serverLimitMessage(e, AppLocalizations.of(context));
      setState(() {
        _busy = false;
        if (_limitText != null) {
          _errorCode = 'LIMIT';
          return;
        }
        _errorCode = [
          'DAILY_CAP_REACHED',
          'CHILD_NOT_ALLOWED',
          'CAPTION_TOO_LONG',
          'EMPTY_MOMENT',
          'MESSAGE_FILTER_BLOCKED',
          'BAD_LINK',
        ].firstWhere(s.contains, orElse: () => 'UNKNOWN');
      });
    }
  }

  String _errorText(AppLocalizations l10n) => switch (_errorCode) {
    'DAILY_CAP_REACHED' => l10n.momentComposerErrorDailyCap,
    'CHILD_NOT_ALLOWED' => l10n.momentComposerErrorNotAllowed,
    'CAPTION_TOO_LONG' => l10n.momentComposerErrorTooLong,
    'EMPTY_MOMENT' => l10n.momentComposerErrorEmpty,
    'MESSAGE_FILTER_BLOCKED' => l10n.messageFilterBlocked,
    'BAD_LINK' => l10n.momentComposerErrorBadLink,
    'TOO_BIG' => l10n.momentComposerErrorTooBig,
    'PICK_FAILED' => l10n.mediaPickFailedMessage,
    'LIMIT' => _limitText ?? l10n.momentComposerErrorGeneric,
    _ => l10n.momentComposerErrorGeneric,
  };

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final remaining = _maxCaption - _caption.text.characters.length;

    // The shared bar (× leading, title centred). SheetFrame lifts the body
    // clear of the keyboard: this sheet's whole content is a text field and a
    // button, and both must stay reachable while typing.
    return SheetFrame(
      title: sentenceCaseOf(context, l10n.momentComposerTitle),
      padding: EdgeInsets.zero,
      // POST is the frame's pinned footer, not the last row of the body: a
      // 9:16 photo plus a caption is taller than what a raised keyboard
      // leaves, and a button at the end of the scroll was off screen until
      // the reader scrolled for it. The body shrinks and scrolls first.
      footer: SheetActionButton(
        label: l10n.momentComposerPost,
        busy: _busy,
        onTap: _canPost && remaining >= 0 ? _post : null,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _MediaSlot(
              image: _image,
              video: _video,
              busy: _busy,
              onCapture: _capture,
              onLibrary: _pickFromLibrary,
              onEdit: _imageSource == null ? null : _editImage,
              onClear: () => setState(() {
                _image = null;
                _imageSource = null;
                _video = null;
              }),
            ),
            const SizedBox(height: 16),
            // The shared composer field: filled, rounded, accent caret.
            SheetTextField(
              controller: _caption,
              maxLines: 3,
              minLines: 1,
              enabled: !_busy,
              hint: l10n.momentComposerCaptionHint,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Spacer(),
                // Only warn as the limit approaches — a permanent counter on a
                // 280-character field is noise for the 280th of posts that get
                // anywhere near it.
                if (remaining <= 40)
                  Text(
                    '$remaining',
                    style: metaText(
                      theme,
                      color: remaining < 0 ? theme.danger : theme.inkMuted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            _LinkSlot(
              link: _link,
              image: _linkImage,
              // A video's poster is its frame, so its link posts without
              // the picture: show the card the way friends will see it.
              showImage: _video == null,
              loading: _linkLoading,
              busy: _busy,
              api: widget.api,
              onAdd: _askLink,
              onRemove: _removeLink,
            ),
            if (_errorCode != null) ...[
              const SizedBox(height: 12),
              FormErrorBanner(_errorText(l10n)),
            ],
          ],
        ),
      ),
    );
  }
}

/// The picture slot: two doors when empty, the framed shot when full.
///
/// Two, not three. There used to be a separate Video tile that only opened
/// the library, so a clip could never be shot here at all. Now both doors
/// take either: the camera has its PHOTO/VIDEO switch and a recents strip
/// that follows it, and the library shows photos and videos in one picker.
class _MediaSlot extends StatelessWidget {
  const _MediaSlot({
    required this.image,
    required this.video,
    required this.busy,
    required this.onCapture,
    required this.onLibrary,
    required this.onEdit,
    required this.onClear,
  });

  final CroppedImage? image;
  final ({Uint8List bytes, Uint8List? poster, String name, String contentType})?
  video;
  final bool busy;
  final VoidCallback onCapture;
  final VoidCallback onLibrary;

  /// Re-opens the cropper on the original bytes. Null when there is nothing to
  /// re-edit — a video, or a camera capture whose raw frame was not kept.
  final VoidCallback? onEdit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final img = image;
    final vid = video;

    if (vid != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(theme.radiusLg),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: vid.poster != null
                  // Image.memory, not RemoteImage: nothing is uploaded yet.
                  ? Image.memory(vid.poster!, fit: BoxFit.cover)
                  : ColoredBox(color: theme.surfaceSunken),
            ),
          ),
          // On web and desktop there is no poster at all — video_thumbnail
          // has no implementation there — so this mark over a flat surface is
          // the designed state, not a loading placeholder.
          const Positioned.fill(child: Center(child: MediaPlayDisc(size: 46))),
          Positioned(
            right: 8,
            top: 8,
            child: MediaOverlayChip(
              icon: CupertinoIcons.xmark,
              semanticLabel: l10n.momentComposerRemovePhoto,
              onTap: busy ? null : onClear,
            ),
          ),
        ],
      );
    }

    if (img != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(theme.radiusLg),
            child: ConstrainedBox(
              // Capped. A 9:16 photo at its true aspect ratio is taller than
              // the phone, and an uncapped preview is what pushed POST off the
              // bottom of the sheet.
              constraints: const BoxConstraints(maxHeight: 300),
              child: AspectRatio(
                aspectRatio: img.width / img.height,
                // Image.memory, not RemoteImage: these bytes have not been
                // uploaded yet and there is no storage id to resolve.
                child: Image.memory(img.bytes, fit: BoxFit.cover),
              ),
            ),
          ),
          Positioned(
            right: 8,
            top: 8,
            child: Row(
              children: [
                if (onEdit != null) ...[
                  MediaOverlayChip(
                    icon: CupertinoIcons.crop,
                    semanticLabel: l10n.momentComposerEditPhoto,
                    onTap: busy ? null : onEdit,
                  ),
                  const SizedBox(width: 6),
                ],
                MediaOverlayChip(
                  icon: CupertinoIcons.xmark,
                  semanticLabel: l10n.momentComposerRemovePhoto,
                  onTap: busy ? null : onClear,
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: _SlotButton(
            icon: CupertinoIcons.camera_fill,
            label: l10n.momentComposerCapture,
            onTap: busy ? null : onCapture,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SlotButton(
            icon: CupertinoIcons.photo_fill_on_rectangle_fill,
            label: l10n.momentComposerLibrary,
            onTap: busy ? null : onLibrary,
          ),
        ),
      ],
    );
  }
}

/// The highlight's link: an "Add link" row when there is none, the preview
/// card friends will see when there is, with an × to take it off and a tap
/// to change the address.
class _LinkSlot extends StatelessWidget {
  const _LinkSlot({
    required this.link,
    required this.image,
    required this.showImage,
    required this.loading,
    required this.busy,
    required this.api,
    required this.onAdd,
    required this.onRemove,
  });

  final LinkPreview? link;
  final CroppedImage? image;
  final bool showImage;
  final bool loading;
  final bool busy;
  final ChatApi api;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final l = link;
    if (l == null) {
      return Opacity(
        opacity: busy ? 0.45 : 1,
        child: SpringPress(
          onTap: busy ? null : onAdd,
          semanticLabel: l10n.momentComposerAddLink,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: quietFill(theme),
              borderRadius: BorderRadius.circular(theme.radiusMd),
            ),
            child: Row(
              children: [
                Icon(CupertinoIcons.link, size: 18, color: theme.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    sentenceCaseOf(context, l10n.momentComposerAddLink),
                    style: groupedTitleStyle(theme).copyWith(
                      color: theme.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final img = showImage ? image : null;
    return Stack(
      children: [
        AnimatedOpacity(
          opacity: loading ? 0.6 : 1,
          duration: const Duration(milliseconds: 180),
          child: LinkPreviewCard(
            preview: l,
            api: api,
            imageBytes: img?.bytes,
            isMine: false,
            insideBubble: false,
            onTap: (_) {
              if (!busy) onAdd();
            },
          ),
        ),
        if (loading)
          const Positioned(
            left: 12,
            bottom: 12,
            child: AppSpinner(radius: 8),
          ),
        Positioned(
          right: 8,
          top: 8,
          child: MediaOverlayChip(
            icon: CupertinoIcons.xmark,
            semanticLabel: l10n.momentComposerRemoveLink,
            onTap: busy ? null : onRemove,
          ),
        ),
      ],
    );
  }
}

class _SlotButton extends StatelessWidget {
  const _SlotButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    // A soft tile with its glyph in an accent disc — the share-sheet action
    // shape — dipping on a spring under the thumb.
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: SpringPress(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 6),
          decoration: BoxDecoration(
            color: quietFill(theme),
            borderRadius: BorderRadius.circular(theme.radiusMd),
          ),
          child: Column(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: theme.accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 24, color: theme.accent),
              ),
              const SizedBox(height: 10),
              // Wraps, then shrinks — never an ellipsis on a tile label.
              FitLabel(
                sentenceCaseOf(context, label),
                style: groupedSubtitleStyle(theme).copyWith(color: theme.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
