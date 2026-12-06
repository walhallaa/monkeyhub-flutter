import 'e2ee_media.dart';
import 'e2ee_service.dart';
import 'e2ee_wire.dart';

/// Turns raw message rows into what `ChatMessage.fromJson` can read, for rows
/// that are ciphertext (`e2ee: 1`, docs/design/e2ee.html 6.2).
///
/// A row is one of three things to a reader:
///  - no `ct`: the server already sent a readable placeholder ("update to
///    read", see `e2eeRead.shapeForReader`); it is passed through untouched;
///  - `ct` and a decrypted payload: the row with `content`, `formatting`,
///    `mentions` and the reply snippet filled in from the payload;
///  - `ct` and no payload: a neutral line, never the raw bytes. While a decrypt
///    is still running the line is an ellipsis; once it failed (or this device
///    has the feature off) it is the localized "couldn't decrypt".
///
/// The shaped copy never carries `ct` or a REAL blob id: a bubble must not
/// try to draw ciphertext as a picture. An attachment's `mediaStorageId` /
/// `posterStorageId` are replaced by synthetic ids (`e2ee-<real id>`, see
/// [E2eeMedia]) whose keys were just registered from the decrypted payload, so
/// every media widget opens them through the usual URL path and gets plaintext.
class E2eeRows implements E2eeRowOpener {
  E2eeRows({required this.service, required this.couldntDecrypt});

  /// The live service, or null while the setting is off.
  final E2eeService? Function() service;

  /// The localized "couldn't decrypt" text.
  final String Function() couldntDecrypt;

  static const pendingText = '…';

  static bool isE2ee(Map<String, dynamic> raw) => raw['e2ee'] == 1;

  /// True when [rows] holds at least one row [shape] would change.
  static bool anyE2ee(Iterable<Object?> rows) {
    for (final r in rows) {
      if (r is Map && r['e2ee'] == 1 && r['ct'] != null) return true;
    }
    return false;
  }

  /// Synchronous, cache only. Pure for plaintext rows (returns [raw] itself).
  Map<String, dynamic> shape(Map<String, dynamic> raw) {
    if (!isE2ee(raw)) return raw;
    final ct = E2eeWire.readBytes(raw['ct']);
    if (ct == null) return raw; // the server's placeholder row
    final svc = service();
    final id = (raw['_id'] ?? raw['id']).toString();
    final fp = E2eeWire.fingerprint(ct);
    Map<String, dynamic>? p;
    if (svc != null) {
      p = svc.cached(raw['roomId'].toString(), id, raw['clientId'] as String?, fp);
    }
    final payload = p == null ? null : E2eePayload.fromJson(p);
    final rowType = raw['type'] as String? ?? 'text';
    if (payload != null) {
      // The sender's own declaration wins over the row's hint.
      final type = payload.type ?? rowType;
      if (payload.media == null && payload.gif == null) {
        if (type == 'text' || type == 'url') return _withPayload(raw, payload);
        if (type == 'sticker') return _withSticker(raw, payload);
      } else if (_mediaTypes.contains(type) && payload.media != null) {
        final out = _withMedia(raw, payload, type);
        if (out != null) return out;
      } else if (type == 'gif' && payload.gif != null) {
        final out = _withGif(raw, payload);
        if (out != null) return out;
      }
    }
    final failed = svc == null || payload != null || svc.hasFailed(id, fp);
    return _neutral(raw, failed ? couldntDecrypt() : pendingText);
  }

  /// Rows whose text is not known yet (so a decrypt should run).
  bool needsDecrypt(Map<String, dynamic> raw) {
    if (!isE2ee(raw)) return false;
    final ct = E2eeWire.readBytes(raw['ct']);
    final svc = service();
    if (ct == null || svc == null) return false;
    final id = (raw['_id'] ?? raw['id']).toString();
    final fp = E2eeWire.fingerprint(ct);
    return svc.cached(raw['roomId'].toString(), id, raw['clientId'] as String?, fp) ==
            null &&
        !svc.hasFailed(id, fp);
  }

  /// Decrypts what the cache lacks, then shapes every row. For the paged paths
  /// (before, after, around, threads): one `decryptBatch` per group.
  @override
  Future<List<Map<String, dynamic>>> shapeAll(
    List<Map<String, dynamic>> rows,
  ) async {
    final svc = service();
    if (svc != null) {
      final todo = [for (final r in rows) if (needsDecrypt(r)) r];
      if (todo.isNotEmpty) await svc.openRows(todo);
    }
    return [for (final r in rows) shape(r)];
  }

  static const _mediaTypes = {'image', 'video', 'videoNote', 'audio', 'file'};

  /// An attachment: caption, dimensions, name, length and the micro-preview from
  /// the payload; the blobs behind synthetic ids. Null when the row lacks the
  /// blob the payload describes.
  Map<String, dynamic>? _withMedia(
    Map<String, dynamic> raw,
    E2eePayload p,
    String type,
  ) {
    final m = p.media!;
    final real = raw['mediaStorageId'];
    if (real is! String || real.isEmpty) return null;
    final media = E2eeMedia.instance;
    final out = _withPayload(raw, p);
    out['type'] = type;
    media.register(real, m.blob, thumb: m.thumb);
    out['mediaStorageId'] = E2eeMedia.idFor(real);
    final poster = raw['posterStorageId'];
    if (poster is String && poster.isNotEmpty && m.poster != null) {
      media.register(poster, m.poster!, thumb: m.thumb);
      out['posterStorageId'] = E2eeMedia.idFor(poster);
    }
    if (m.width != null) out['mediaWidth'] = m.width;
    if (m.height != null) out['mediaHeight'] = m.height;
    if (m.durationMs != null) out['mediaDurationMs'] = m.durationMs;
    if (m.fileName != null) out['fileName'] = m.fileName;
    if (m.mime != null) out['mimeType'] = m.mime;
    // The stored size is the padded ciphertext; the person sees the real one.
    out['fileSize'] = m.blob.plainLen;
    if (m.spoiler) out['mediaSpoiler'] = true;
    return out;
  }

  /// The host rule the server applied to plaintext GIFs (`isKlipyUrl`): https,
  /// no credentials, klipy.com or a subdomain. The server cannot check a GIF
  /// inside `ct`, so the reader does.
  static bool isKlipyUrl(Object? url) {
    if (url is! String) return false;
    final u = Uri.tryParse(url);
    if (u == null || u.scheme != 'https' || u.userInfo.isNotEmpty) return false;
    final h = u.host.toLowerCase();
    return h == 'klipy.com' || h.endsWith('.klipy.com');
  }

  Map<String, dynamic>? _withGif(Map<String, dynamic> raw, E2eePayload p) {
    final g = p.gif!;
    if (!isKlipyUrl(g['u'])) return null;
    final preview = g['p'];
    if (preview != null && !isKlipyUrl(preview)) return null;
    final out = _withPayload(raw, p);
    out['type'] = 'gif';
    out['mediaSource'] = 'klipy';
    out['mediaUrl'] = g['u'];
    if (preview != null) out['mediaPreviewUrl'] = preview;
    if (g['r'] is String) out['mediaRef'] = g['r'];
    if (g['w'] is num) out['mediaWidth'] = g['w'];
    if (g['ht'] is num) out['mediaHeight'] = g['ht'];
    return out;
  }

  /// A pack sticker: a public reference the server kept on the row.
  Map<String, dynamic> _withSticker(Map<String, dynamic> raw, E2eePayload p) {
    final out = _withPayload(raw, p);
    out['type'] = 'sticker';
    for (final k in const ['stickerId', 'stickerStorageId', 'stickerFormat']) {
      if (raw[k] != null) out[k] = raw[k];
    }
    return out;
  }

  Map<String, dynamic> _base(Map<String, dynamic> raw) {
    final out = Map<String, dynamic>.of(raw);
    for (final k in const [
      'ct',
      'frank',
      'mediaStorageId',
      'posterStorageId',
      'stickerStorageId',
    ]) {
      out.remove(k);
    }
    return out;
  }

  Map<String, dynamic> _neutral(Map<String, dynamic> raw, String text) {
    final out = _base(raw);
    out['type'] = 'text';
    out['content'] = text;
    out.remove('formatting');
    out.remove('linkPreview');
    final rp = out['replyToPreview'];
    if (rp is Map) {
      out['replyToPreview'] = {...rp.cast<String, dynamic>(), 'contentPreview': ''};
    }
    return out;
  }

  Map<String, dynamic> _withPayload(Map<String, dynamic> raw, E2eePayload p) {
    final out = _base(raw);
    out['content'] = p.text;
    if (p.formatting.isNotEmpty) {
      out['formatting'] = p.formatting;
    } else {
      out.remove('formatting');
    }
    if (p.mentions.isNotEmpty) out['mentions'] = p.mentions;
    if (p.mentionsEveryone) out['mentionsEveryone'] = true;
    final rp = out['replyToPreview'];
    if (rp is Map && p.reply != null) {
      // The server keeps who and what kind; the quoted text came from the sender.
      out['replyToPreview'] = {
        ...p.reply!,
        ...rp.cast<String, dynamic>(),
        'contentPreview': p.reply!['contentPreview'] ?? '',
        'senderName': p.reply!['senderName'] ?? '',
      };
    }
    return out;
  }
}

/// What `ChatApi` asks to turn a page of raw rows into readable ones.
abstract class E2eeRowOpener {
  Future<List<Map<String, dynamic>>> shapeAll(List<Map<String, dynamic>> rows);
}
