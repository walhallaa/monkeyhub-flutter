import 'package:flutter/foundation.dart';

import '../e2ee/e2ee_media.dart' show E2eeSealedUpload;
import '../media/upload_service.dart';

/// The bytes of an outgoing attachment, held only while it is on its way up.
///
/// Attached to the optimistic [ChatMessage] so the sender's own bubble can paint
/// the picture they just chose, immediately, from memory. Before this the bubble
/// was only built once the upload had finished and a storage id existed — so the
/// sender watched an unchanged transcript for the length of the upload and then
/// had their photo fetched back down from the server, over the network, having
/// just sent it up.
///
/// Not part of [ChatMessage.toJson] — that map is the transcript cache's record
/// of a message, and the transcript cache is only ever handed server-parsed
/// messages. The one place these bytes reach the disk is the outbox
/// (`CacheStore.scheduleSaveOutbox`), which writes them beside the unsent
/// message they belong to, under the sender's own cache directory, so a send
/// that had not finished going up survives a restart and can still be retried.
/// They are deleted the moment the send lands or is discarded, and with the
/// rest of the directory on sign-out.
class PendingUpload {
  PendingUpload({
    required this.bytes,
    required this.contentType,
    this.posterBytes,
  });

  final Uint8List bytes;
  final String contentType;

  /// A JPEG still frame to upload alongside [bytes], for a video.
  ///
  /// Null on everything else, and on videos from web and desktop where
  /// extraction is not possible at all — see [VideoPoster].
  ///
  /// Kept here rather than queued as its own send because the poster is
  /// meaningless without the video: it must land in the same message, and a
  /// failure to upload it must not fail the video. The queue therefore uploads
  /// it first, best-effort, and carries on regardless.
  final Uint8List? posterBytes;

  /// Set by the upload step when the bytes went up as CIPHERTEXT (encrypted
  /// rooms, design 12): the keys the message must carry. Never persisted; a
  /// send restored after a restart re-encrypts with a fresh key.
  E2eeSealedUpload? sealed;

  /// 0..1 where the transport can honestly measure it, null where it cannot —
  /// see [UploadService] for why the browser can only ever be indeterminate.
  ///
  /// A [ValueNotifier] rather than a field on the message: progress ticks about
  /// ten times a second, and routing that through the repository's
  /// `notifyListeners` would rebuild the entire transcript — every bubble, every
  /// avatar, every date divider — to move an arc three pixels. The tile listens
  /// to this directly and repaints alone.
  final ValueNotifier<double?> progress = ValueNotifier(null);

  /// Cancel handle for the request in flight, so leaving the upload behind can
  /// actually stop it rather than just stop caring about it.
  UploadTask? task;

  /// True once [dispose] has run. Guards the late arrival of a progress callback
  /// from a request that was cancelled — writing to a disposed notifier throws.
  bool get disposed => _disposed;
  bool _disposed = false;

  void report(double value) {
    if (_disposed) return;
    progress.value = value;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    task?.cancel();
    progress.dispose();
  }
}
