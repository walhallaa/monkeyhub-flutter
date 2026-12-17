
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../backend/chat_api.dart';
import 'document_saver.dart';
import 'file_meta.dart';
import '../ui/foundation/caps.dart';

/// How a received document can be looked at without leaving the app.
enum DocumentPreviewKind {
  /// Plain text. The file viewer (lib/viewers/) draws it; kept as its own
  /// value because older callers branch on it.
  text,

  /// Opened in the app's own fullscreen photo viewer — pinch, pan, save.
  ///
  /// Reachable because a picture CAN be sent as a document: picking a photo
  /// through the file browser keeps it unrecompressed, which is the whole
  /// reason somebody would. Before this it arrived as a grey plate with a
  /// `PNG` badge on it and no way to see the picture short of downloading it.
  image,

  /// Handed to the platform's own document previewer — QuickLook on iOS and
  /// macOS. Covers PDF, EPUB, Pages/Numbers/Keynote, Office, RTF and every
  /// other format Apple renders, which is a longer list than anything this
  /// app could carry a renderer for.
  native,

  /// Nothing in the app can render it. The OS hand-off is the whole story.
  none,
}

/// The OS document previewer (QuickLook on iOS and macOS), and the decision
/// of when to reach for it.
///
/// Since 2026-12-17 the file viewer (lib/viewers/, docs/design/file-viewers.html)
/// renders most formats in-app and calls [openNative] only for what it has no
/// body for, on Apple, where QuickLook shows Office and iWork documents better
/// than anything this app could carry. The earlier stance here, "carry no
/// renderer at all", was reversed then; its reasoning about fidelity still
/// holds for those formats, which is why they stay with QuickLook.
class DocumentPreview {
  const DocumentPreview._();

  static const MethodChannel _channel = MethodChannel('monkeyhub/preview');

  /// Whether the platform has a document previewer of its own.
  ///
  /// iOS and macOS, via QuickLook. Android's equivalent is an `ACTION_VIEW`
  /// intent, which is the OS hand-off this already does — an in-app preview
  /// there would mean shipping a renderer, which is the thing this class
  /// exists to avoid. A browser can only offer the download it already offers.
  ///
  /// Read through `defaultTargetPlatform` rather than `dart:io`'s `Platform`
  /// so the getter is safe to evaluate on web, where `dart:io` is a stub that
  /// throws.
  static bool get nativeAvailable =>
      Caps.nativeApple;

  /// What a tap on this document should do.
  static DocumentPreviewKind kindFor({
    required String? mimeType,
    required String fileName,
  }) {
    if (isPlainTextFile(mimeType: mimeType, fileName: fileName)) {
      return DocumentPreviewKind.text;
    }
    if (_isViewableImage(mimeType: mimeType, fileName: fileName)) {
      return DocumentPreviewKind.image;
    }
    if (nativeAvailable &&
        _quickLookable(mimeType: mimeType, fileName: fileName)) {
      return DocumentPreviewKind.native;
    }
    return DocumentPreviewKind.none;
  }

  /// Fetches [storageId] and shows it in the platform previewer.
  ///
  /// Returns false when the platform declined — an older build with no native
  /// half, a format QuickLook turned out not to handle, a previewer that could
  /// not be presented — and the caller falls back to the OS hand-off. Never
  /// throws for those; a failed preview must degrade into the behaviour that
  /// was there before it, not into an error.
  ///
  /// Throws [FileUnavailable] and transport errors from the fetch, which the
  /// caller already reports on the tile.
  static Future<bool> openNative({
    required ChatApi api,
    required String storageId,
    required String fileName,
  }) async {
    if (!nativeAvailable) return false;
    final Uint8List bytes =
        await DocumentSaver.fetchBytes(
            api: api, storageId: storageId, fileName: fileName);
    return showBytes(bytes, fileName: fileName);
  }

  /// [openNative] for bytes already in hand: the file viewer's "Open in
  /// Quick Look", an archive entry, an edited copy. Same false-not-throw
  /// contract.
  static Future<bool> showBytes(
    Uint8List bytes, {
    required String fileName,
  }) async {
    if (!nativeAvailable) return false;
    try {
      final shown = await _channel.invokeMethod<bool>('show', {
        'bytes': bytes,
        // QuickLook identifies the file by its EXTENSION and by nothing else —
        // it never sniffs — so a name without one previews as plain bytes and
        // renders a hex dump of a book. `_named` guarantees there is one.
        'fileName': _named(fileName, mimeType: null),
      });
      return shown ?? false;
    } on MissingPluginException {
      // A build that predates the native half.
      return false;
    } on PlatformException catch (e) {
      debugPrint('preview: platform declined $fileName: ${e.message}');
      return false;
    }
  }

  /// A filename QuickLook can work with.
  ///
  /// The App Store's link-preview blob is the case this exists for: five
  /// characters, no dot, 273 KB of PNG. Apple's previewer reads the extension
  /// and only the extension, so an extensionless name is a guaranteed failure
  /// no matter what the bytes are.
  static String _named(String fileName, {required String? mimeType}) {
    if (fileExtensionOf(fileName).isNotEmpty) return fileName;
    final guessed = _extensionForMime(mimeType);
    final base = fileName.trim().isEmpty ? 'document' : fileName.trim();
    return guessed == null ? base : '$base.$guessed';
  }

  static String? _extensionForMime(String? mimeType) {
    switch (mimeType) {
      case 'application/pdf':
        return 'pdf';
      case 'application/epub+zip':
        return 'epub';
      case 'image/png':
        return 'png';
      case 'image/jpeg':
        return 'jpg';
      default:
        return null;
    }
  }

  /// Formats this app already draws, sent as documents rather than as photos.
  ///
  /// Deliberately the same set `drop_classifier.dart` calls renderable, minus
  /// the fragile tier: a `.heic` document opens in the OS previewer on an
  /// Apple platform (which can decode it) rather than in a Flutter viewer that
  /// may not.
  static bool _isViewableImage({
    required String? mimeType,
    required String fileName,
  }) {
    const drawable = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
    final ext = fileExtensionOf(fileName);
    if (ext.isNotEmpty) return drawable.contains(ext);
    // No extension to read — which is exactly the shape the App Store's blob
    // arrives in — so the declared type is all there is.
    switch (mimeType) {
      case 'image/png':
      case 'image/jpeg':
      case 'image/gif':
      case 'image/webp':
      case 'image/bmp':
        return true;
      default:
        return false;
    }
  }

  /// Whether QuickLook is worth asking about.
  ///
  /// A allow-list rather than "everything that is not text or an image",
  /// because the failure is ugly: QuickLook renders an unknown file as a page
  /// of nothing, which reads as a broken document rather than as a format
  /// nobody can open. Anything not listed keeps the OS hand-off, which is
  /// honest.
  static bool _quickLookable({
    required String? mimeType,
    required String fileName,
  }) {
    const byExtension = {
      'pdf', 'epub', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'rtf',
      'pages', 'numbers', 'key', 'csv', 'md', 'heic', 'heif', 'tiff', 'tif',
      'svg', 'ics', 'vcf', 'log', 'json', 'xml', 'html', 'htm',
    };
    final ext = fileExtensionOf(fileName);
    if (ext.isNotEmpty) return byExtension.contains(ext);
    const byMime = {
      'application/pdf',
      'application/epub+zip',
      'application/rtf',
      'image/heic',
      'image/tiff',
      'image/svg+xml',
    };
    return mimeType != null && byMime.contains(mimeType);
  }
}
