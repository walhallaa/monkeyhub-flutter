import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show Digest, sha256;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import 'e2ee.dart';
import 'e2ee_wire.dart';
import 'e2ee_int.dart';

/// Encrypted media (docs/design/e2ee.html 12).
///
/// SEND: a random key per file, the whole file sealed with the chunked media
/// AEAD (64 KiB segments, Padme padding) BEFORE it is uploaded, so the upload
/// path only ever sees ciphertext. The key, true length and ciphertext hash
/// travel inside the MLS message (`E2eeMediaBlock`).
///
/// RECEIVE: every consumer in the app already turns a storage id into a URL
/// (`ChatApi.getFileUrl`) and fetches it with an `http.Client` (the video,
/// audio and document caches, the image cache's file service, the viewers). So
/// an encrypted attachment is surfaced as a synthetic storage id
/// (`e2ee-<real id>`) whose "URL" is `e2ee-media:<real id>`, and [mediaClient]
/// answers that scheme by downloading the real blob and decrypting it segment
/// by segment into a plaintext response body. The consumers then write
/// plaintext into their own caches (which sit in the file-protected cache
/// directories) and need no other change. Nothing decrypted is kept here.
class E2eeMedia {
  E2eeMedia._();
  static final E2eeMedia instance = E2eeMedia._();

  /// For tests: a fresh instance with its own registry.
  @visibleForTesting
  factory E2eeMedia.test({required E2ee e2ee}) => E2eeMedia._().._e2ee = e2ee;

  E2ee? _e2ee;
  E2ee get e2ee => _e2ee ?? E2ee.instance;
  set e2ee(E2ee v) => _e2ee = v;

  /// The real URL of a storage id (`files:getFileUrl`). Set by the repository.
  Future<String?> Function(String storageId)? resolveUrl;

  /// The client that fetches the CIPHERTEXT. Tests inject one.
  http.Client Function() rawClient = http.Client.new;

  static const idPrefix = 'e2ee-';
  static const urlScheme = 'e2ee-media';

  /// Largest file this build seals in one piece (the whole plaintext and its
  /// ciphertext are held in memory at once, as the upload path already does).
  static const maxSealBytes = 48 * 1024 * 1024;

  static bool isMediaId(String? id) => id != null && id.startsWith(idPrefix);

  /// The synthetic id the UI holds for [realStorageId].
  static String idFor(String realStorageId) => '$idPrefix$realStorageId';

  static String? realIdOf(String? id) =>
      isMediaId(id) ? id!.substring(idPrefix.length) : null;

  /// The URL a consumer fetches for a synthetic id.
  static String urlFor(String id) => '$urlScheme:${realIdOf(id) ?? id}';

  // ---- registry ---------------------------------------------------------

  final Map<String, E2eeBlobKey> _keys = {};
  final Map<String, Uint8List> _thumbs = {};

  /// Teaches the registry a blob's secrets. Called whenever a row is shaped
  /// from its decrypted payload, so a bubble can never hold an id the client
  /// cannot open. Idempotent and cheap.
  void register(String realStorageId, E2eeBlobKey key, {Uint8List? thumb}) {
    _keys[realStorageId] = key;
    if (thumb != null) _thumbs[realStorageId] = thumb;
  }

  bool knows(String id) => _keys.containsKey(realIdOf(id) ?? id);

  /// The inline micro-preview for a synthetic id, if the payload carried one.
  Uint8List? thumbFor(String? id) {
    final real = realIdOf(id);
    return real == null ? null : _thumbs[real];
  }

  /// Sign-out: forget every key.
  void clear() {
    _keys.clear();
    _thumbs.clear();
  }

  // ---- send -------------------------------------------------------------

  /// Seals [plaintext] under a fresh key. The returned blob is the ONLY thing
  /// to upload; the key never leaves this device except inside `ct`.
  Future<SealedBlob> seal(Uint8List plaintext, {E2ee? engine}) async {
    if (plaintext.length > maxSealBytes) {
      throw const E2eeMediaException('too big to encrypt');
    }
    final crypto = engine ?? e2ee;
    final key = await crypto.mediaGenerateKey();
    final enc = await crypto.mediaEncrypt(key: key, plaintext: plaintext);
    return SealedBlob(
      blob: enc.blob,
      key: E2eeBlobKey(
        key: key,
        plainLen: i64(enc.info.plainLen),
        cipherSha256: enc.info.cipherSha256,
      ),
    );
  }

  // ---- receive ----------------------------------------------------------

  /// Decrypts the blob behind [realStorageId], as a plaintext byte stream.
  /// Throws [E2eeMediaException] (also mid-stream, once the whole ciphertext has
  /// been seen) for an unknown id, a wrong length, a bad key, a segment that
  /// was changed, reordered or cut, or a ciphertext whose SHA-256 differs from
  /// the one inside the message. A consumer that gets the error deletes its
  /// partial file, so nothing unauthenticated is kept.
  Stream<Uint8List> decryptStream(
    String realStorageId, {
    http.Client? client,
  }) async* {
    final k = _keys[realStorageId];
    if (k == null) throw const E2eeMediaException('no key for this file');
    final layout = await e2ee.mediaLayout(k.plainLen);
    final resolve = resolveUrl;
    if (resolve == null) throw const E2eeMediaException('not ready');
    final url = await resolve(realStorageId);
    if (url == null || url.isEmpty) throw const E2eeMediaException('gone');

    final owned = client == null;
    final c = client ?? rawClient();
    try {
      final resp = await c.send(http.Request('GET', Uri.parse(url)));
      if (resp.statusCode != 200) {
        throw E2eeMediaException('status ${resp.statusCode}');
      }
      final cipherLen = i64(layout.cipherLen);
      final declared = resp.contentLength;
      if (declared != null && declared != cipherLen) {
        throw const E2eeMediaException('unexpected length');
      }
      final full = i64(layout.fullSegmentCipherLen);
      final segments = i64(layout.segments);
      final header = i64(layout.headerLen);
      final lastLen = cipherLen - header - (segments - 1) * full;

      final digestSink = _DigestSink();
      final hasher = sha256.startChunkedConversion(digestSink);
      final pending = BytesBuilder(copy: false);
      Uint8List? head;
      var index = 0;
      var received = 0;

      Uint8List take(int n) {
        final all = pending.takeBytes();
        if (all.length > n) pending.add(Uint8List.sublistView(all, n));
        return Uint8List.sublistView(all, 0, n);
      }

      await for (final chunk in resp.stream) {
        received += chunk.length;
        if (received > cipherLen) {
          throw const E2eeMediaException('unexpected length');
        }
        hasher.add(chunk);
        pending.add(chunk is Uint8List ? chunk : Uint8List.fromList(chunk));
        while (true) {
          if (head == null) {
            if (pending.length < header) break;
            head = Uint8List.fromList(take(header));
          }
          if (index >= segments) break;
          final need = index + 1 == segments ? lastLen : full;
          if (pending.length < need) break;
          final ct = take(need);
          Uint8List pt;
          try {
            pt = await e2ee.mediaDecryptSegment(
              key: k.key,
              header: head,
              plainLen: k.plainLen,
              index: index,
              segmentCt: ct,
            );
          } catch (_) {
            throw const E2eeMediaException('authentication failed');
          }
          index++;
          if (pt.isNotEmpty) yield pt;
        }
      }
      if (received != cipherLen || index != segments) {
        throw const E2eeMediaException('truncated');
      }
      hasher.close();
      if (!_same(digestSink.value!.bytes, k.cipherSha256)) {
        throw const E2eeMediaException('hash mismatch');
      }
    } finally {
      if (owned) c.close();
    }
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d == 0;
  }

  /// A client that answers `e2ee-media:` and delegates everything else.
  http.Client wrap(http.Client inner) => _E2eeClient(this, inner);
}

/// What the upload step leaves on a `PendingUpload` once an attachment went up
/// encrypted: everything `ct` must carry, kept for the post and for retries.
class E2eeSealedUpload {
  const E2eeSealedUpload({
    required this.main,
    required this.storedSize,
    this.poster,
    this.thumb,
  });

  /// The attachment's key, true length and ciphertext hash.
  final E2eeBlobKey main;

  /// Size of the stored (padded) ciphertext: what the server's quota counts.
  final int storedSize;

  /// The video poster's, when one was uploaded (it is its own encrypted blob).
  final E2eeBlobKey? poster;

  /// The inline micro-preview.
  final Uint8List? thumb;
}

/// What [E2eeMedia.seal] returns.
class SealedBlob {
  const SealedBlob({required this.blob, required this.key});
  final Uint8List blob;
  final E2eeBlobKey key;
}

class E2eeMediaException implements Exception {
  const E2eeMediaException(this.reason);
  final String reason;
  @override
  String toString() => 'E2eeMediaException: $reason';
}

class _DigestSink implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

class _E2eeClient extends http.BaseClient {
  _E2eeClient(this._media, this._inner);
  final E2eeMedia _media;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.scheme != E2eeMedia.urlScheme) return _inner.send(request);
    final real = request.url.path;
    final k = _media._keys[real];
    if (k == null) {
      return http.StreamedResponse(
        const Stream<List<int>>.empty(),
        404,
        request: request,
      );
    }
    return http.StreamedResponse(
      _media.decryptStream(real),
      200,
      contentLength: k.plainLen,
      // Plaintext never changes under an id: let image caches keep it.
      headers: const {'cache-control': 'private, max-age=31536000'},
      request: request,
    );
  }

  @override
  void close() => _inner.close();
}

/// The client every media consumer should fetch storage URLs with: a plain
/// `http.Client`, plus the `e2ee-media:` scheme.
http.Client mediaClient() => E2eeMedia.instance.wrap(http.Client());

/// `http.get` for a storage URL that may be an encrypted attachment's.
Future<http.Response> mediaGet(Uri url) async {
  final c = mediaClient();
  try {
    return await c.get(url);
  } finally {
    c.close();
  }
}

// ---- micro-preview --------------------------------------------------------

/// Longest side of the inline preview.
const int kE2eeThumbSide = 32;

/// A tiny JPEG of [source] (a photo, or a video's poster) for the payload, or
/// null when [source] cannot be decoded or will not fit in
/// [E2eeMediaBlock.maxThumbBytes]. Off the UI thread: the decode is full size.
Future<Uint8List?> e2eeMicroThumb(Uint8List? source) async {
  if (source == null || source.isEmpty) return null;
  try {
    return await compute(_shrink, source);
  } catch (e) {
    debugPrint('e2eeMicroThumb: $e');
    return null;
  }
}

Uint8List? _shrink(Uint8List source) {
  final decoded = img.decodeImage(source);
  if (decoded == null) return null;
  final wide = decoded.width >= decoded.height;
  final small = img.copyResize(
    decoded,
    width: wide ? kE2eeThumbSide : null,
    height: wide ? null : kE2eeThumbSide,
    interpolation: img.Interpolation.average,
  );
  for (final q in const [60, 40, 20]) {
    final out = img.encodeJpg(small, quality: q);
    if (out.length <= E2eeMediaBlock.maxThumbBytes) return out;
  }
  return null;
}
