import 'dart:convert';
import 'dart:typed_data';

/// How bytes cross the Convex wire (docs/design/e2ee.html 6.1: `v.bytes()`).
///
/// `convex_flutter` JSON-encodes each argument (`utils.buildArgs`) and the Rust
/// side turns it into a Convex value with the crate's own JSON rules
/// (`convex-0.10.4/src/value/json`): bytes are `{"$bytes": "<standard base64,
/// padded>"}` going out AND coming back (`serde_json::Value::from(Value)`).
/// A bare base64 string would be a `v.string()`, which every bytes validator
/// refuses, and a bare number list would be an array.
///
/// Decoding is lenient on purpose: it also takes a bare base64 string and a
/// list of ints, so a transport that flattens bytes differently (the web
/// client, a test fake) still reads.
class E2eeWire {
  const E2eeWire._();

  /// The value to put in an args map for a `v.bytes()` argument.
  static Map<String, String> bytes(List<int> b) => {
        r'$bytes': base64.encode(b),
      };

  static Map<String, String>? bytesOrNull(List<int>? b) =>
      b == null ? null : bytes(b);

  /// A `v.bytes()` value read back from a result, or null if it is not bytes.
  static Uint8List? readBytes(Object? v) {
    try {
      if (v is Map) {
        final inner = v[r'$bytes'];
        if (inner is String) return Uint8List.fromList(base64.decode(inner));
        return null;
      }
      if (v is String) return Uint8List.fromList(base64.decode(v));
      if (v is List) return Uint8List.fromList(v.cast<int>());
    } catch (_) {}
    return null;
  }

  /// A Convex `v.number()` can come back as `3` or `3.0`.
  static int readInt(Object? v, [int fallback = 0]) =>
      v is num ? v.toInt() : fallback;

  /// A short fingerprint of a ciphertext: length plus two independent 32-bit
  /// FNV-1a runs. Keys the decrypted cache, so an EDIT (new ct, same row id)
  /// never shows the old text. Not a security primitive.
  static String fingerprint(List<int> ct) {
    var a = 0x811c9dc5;
    var b = 0x01000193 ^ 0x9747b28c;
    for (final x in ct) {
      a = ((a ^ x) * 0x01000193) & 0xffffffff;
      b = ((b ^ (x + 31)) * 0x85ebca6b) & 0xffffffff;
    }
    return '${ct.length}:${a.toRadixString(16)}:${b.toRadixString(16)}';
  }
}

/// One device row of [E2eeAccountKeys].
class E2eeDeviceRow {
  const E2eeDeviceRow({
    required this.deviceKeyId,
    required this.deviceId,
    required this.sigPublic,
    required this.hpkePublic,
    required this.credential,
  });
  final String deviceKeyId;
  final String deviceId;
  final Uint8List sigPublic;
  final Uint8List hpkePublic;
  final Uint8List credential;
}

/// `e2ee.getAccountKeys` for one person. [askPublic] is null when they have no
/// account, [forbidden] when the server refused to show them.
class E2eeAccountKeys {
  const E2eeAccountKeys({
    required this.userId,
    this.askPublic,
    this.devices = const [],
    this.forbidden = false,
  });
  final String userId;
  final Uint8List? askPublic;
  final List<E2eeDeviceRow> devices;
  final bool forbidden;
}

/// One `e2ee.claimKeyPackages` result. [kp] is set for `ok` and `lastResort`.
class E2eeClaim {
  const E2eeClaim({required this.deviceKeyId, required this.status, this.kp});
  final String deviceKeyId;
  final String status;
  final Uint8List? kp;
  bool get usable => kp != null && (status == 'ok' || status == 'lastResort');
}

class E2eeDmEligibility {
  const E2eeDmEligibility({
    required this.eligible,
    required this.alreadyE2ee,
    required this.hasGroup,
    this.reason,
    this.waitingOn = const [],
  });
  final bool eligible;
  final bool alreadyE2ee;
  final bool hasGroup;
  final String? reason;
  final List<String> waitingOn;
}

class E2eeGroupRef {
  const E2eeGroupRef({
    required this.groupId,
    required this.epoch,
    this.pendingRemovals = 0,
    this.needsAdds,
  });
  final String groupId;
  final int epoch;
  final int pendingRemovals;

  /// The server's answer to "does some keyed device of the roster hold no
  /// leaf yet". Null: the server did not say (older backend, or a roster too
  /// big to answer cheaply), so the client checks on its own throttle.
  final bool? needsAdds;
}

class E2eeCommitRow {
  const E2eeCommitRow({required this.epoch, required this.commit});
  final int epoch;
  final Uint8List commit;
}

class E2eeCommitPage {
  const E2eeCommitPage({
    required this.groupEpoch,
    required this.more,
    required this.commits,
  });
  final int groupEpoch;
  final bool more;
  final List<E2eeCommitRow> commits;
}

class E2eeWelcomeRow {
  const E2eeWelcomeRow({required this.groupId, required this.welcome});
  final String groupId;
  final Uint8List welcome;
}

class E2eeWelcomePage {
  const E2eeWelcomePage({required this.welcomes, required this.more});
  final List<E2eeWelcomeRow> welcomes;
  final bool more;
}

class E2eeKeyPackageStatus {
  const E2eeKeyPackageStatus({
    required this.deviceKeyId,
    required this.remaining,
    required this.hasLastResort,
  });
  final String deviceKeyId;
  final int remaining;
  final bool hasLastResort;
}

/// One encrypted blob's secrets, as they travel inside `ct` (design 12): the
/// per-file key, the true length (the stored blob is Padme padded) and the
/// SHA-256 of the stored ciphertext. The blob's storage id is on the row.
class E2eeBlobKey {
  const E2eeBlobKey({
    required this.key,
    required this.plainLen,
    required this.cipherSha256,
  });

  final Uint8List key;
  final int plainLen;
  final Uint8List cipherSha256;

  Map<String, dynamic> toJson(String k, String n, String h) => {
        k: base64.encode(key),
        n: plainLen,
        h: base64.encode(cipherSha256),
      };

  /// Null unless all three parts are present and well formed.
  static E2eeBlobKey? fromJson(
    Map<String, dynamic> j,
    String k,
    String n,
    String h,
  ) {
    try {
      final key = j[k];
      final len = j[n];
      final sha = j[h];
      if (key is! String || len is! num || sha is! String) return null;
      final kb = base64.decode(key);
      final sb = base64.decode(sha);
      if (kb.length != 32 || sb.length != 32 || len < 0) return null;
      return E2eeBlobKey(
        key: Uint8List.fromList(kb),
        plainLen: len.toInt(),
        cipherSha256: Uint8List.fromList(sb),
      );
    } catch (_) {
      return null;
    }
  }
}

/// The media part of a payload (design 12): everything the server must not see
/// about an attachment. The blob itself is `messages.mediaStorageId`.
class E2eeMediaBlock {
  const E2eeMediaBlock({
    required this.blob,
    this.mime,
    this.width,
    this.height,
    this.durationMs,
    this.fileName,
    this.thumb,
    this.poster,
    this.spoiler = false,
  });

  final E2eeBlobKey blob;
  final String? mime;
  final double? width;
  final double? height;
  final int? durationMs;
  final String? fileName;

  /// A tiny JPEG (design 12 "micro-preview"), inline so the bubble paints an
  /// exact-aspect picture before the blob arrives. At most [maxThumbBytes].
  final Uint8List? thumb;

  /// The video poster blob (`messages.posterStorageId`), with its own key.
  final E2eeBlobKey? poster;
  final bool spoiler;

  static const maxThumbBytes = 4096;

  Map<String, dynamic> toJson() => {
        ...blob.toJson('k', 'n', 'h'),
        if (mime != null) 'm': mime,
        if (width != null) 'w': width,
        if (height != null) 'ht': height,
        if (durationMs != null) 'd': durationMs,
        if (fileName != null) 'fn': fileName,
        if (thumb != null) 'th': base64.encode(thumb!),
        if (poster != null) ...poster!.toJson('pk', 'pn', 'ph'),
        if (spoiler) 'sp': true,
      };

  static E2eeMediaBlock? fromJson(Map<String, dynamic> j) {
    final blob = E2eeBlobKey.fromJson(j, 'k', 'n', 'h');
    if (blob == null) return null;
    Uint8List? thumb;
    final th = j['th'];
    if (th is String) {
      try {
        final b = base64.decode(th);
        if (b.length <= maxThumbBytes) thumb = Uint8List.fromList(b);
      } catch (_) {}
    }
    return E2eeMediaBlock(
      blob: blob,
      mime: j['m'] as String?,
      width: (j['w'] as num?)?.toDouble(),
      height: (j['ht'] as num?)?.toDouble(),
      durationMs: (j['d'] as num?)?.toInt(),
      fileName: j['fn'] as String?,
      thumb: thumb,
      poster: j.containsKey('pk') ? E2eeBlobKey.fromJson(j, 'pk', 'pn', 'ph') : null,
      spoiler: j['sp'] == true,
    );
  }
}

/// The plaintext that rides INSIDE `ct` (docs/design/e2ee.html 6.2). Versioned
/// JSON, UTF-8.
///
/// Version 1: text, formatting, mentions, the reply snippet. Version 2 adds
/// [type], [media] (photos, video, voice, files: keys, dimensions, name,
/// thumbnail) and [gif]; it is written ONLY when one of those is present, so a
/// text message stays version 1 and every build that reads version 1 keeps
/// reading text. Both versions decode here.
class E2eePayload {
  const E2eePayload({
    required this.text,
    this.formatting = const [],
    this.mentions = const [],
    this.mentionsEveryone = false,
    this.reply,
    this.edit = 0,
    this.type,
    this.media,
    this.gif,
  });

  /// The newest version this build writes and reads.
  static const version = 2;

  /// What a text-only payload is written as.
  static const textVersion = 1;

  /// Text, or the caption of an attachment.
  final String text;

  /// `FormattingEntity.toJson()` maps, kept raw so this file stays model-free.
  final List<Map<String, dynamic>> formatting;

  /// `{userId, username}` maps.
  final List<Map<String, dynamic>> mentions;
  final bool mentionsEveryone;

  /// `ReplyPreview.toJson()` of the quoted message, when this is a reply.
  final Map<String, dynamic>? reply;

  /// Client edit counter (design 9): 0 for the original, +1 per edit.
  final int edit;

  /// The message type the SENDER declared (`image`, `video`, ...). The server's
  /// row type is only a hint it cannot verify; a reader trusts this one.
  final String? type;

  /// Set for photo, video, video note, voice note and file messages.
  final E2eeMediaBlock? media;

  /// A KLIPY GIF: `{s: source, u: url, p: previewUrl, r: ref, w, ht}`. The host
  /// allowlist the server applied to plaintext GIFs is the reader's job now.
  final Map<String, dynamic>? gif;

  bool get isV2 => type != null || media != null || gif != null;

  Map<String, dynamic> toJson() => {
        'v': isV2 ? version : textVersion,
        't': text,
        if (formatting.isNotEmpty) 'f': formatting,
        if (mentions.isNotEmpty) 'm': mentions,
        if (mentionsEveryone) 'me': true,
        if (reply != null) 'r': reply,
        if (edit != 0) 'n': edit,
        if (type != null) 'ty': type,
        if (media != null) 'x': media!.toJson(),
        if (gif != null) 'g': gif,
      };

  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(toJson())));

  /// Null for anything that is not a version this build understands.
  static E2eePayload? tryDecode(List<int> bytes) {
    try {
      final j = jsonDecode(utf8.decode(bytes));
      if (j is! Map) return null;
      return fromJson(j.cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  static E2eePayload? fromJson(Map<String, dynamic> j) {
    final v = j['v'];
    if (v is! num || v < 1 || v > version || j['t'] is! String) return null;
    List<Map<String, dynamic>> maps(Object? o) => o is List
        ? [
            for (final e in o)
              if (e is Map) e.cast<String, dynamic>(),
          ]
        : const [];
    final r = j['r'];
    E2eeMediaBlock? media;
    if (v >= 2 && j['x'] != null) {
      // A malformed media block is a payload this build cannot use: refusing
      // it is safer than drawing a bubble that points at nothing.
      final x = j['x'];
      media = x is Map ? E2eeMediaBlock.fromJson(x.cast<String, dynamic>()) : null;
      if (media == null) return null;
    }
    final g = j['g'];
    return E2eePayload(
      text: j['t'] as String,
      formatting: maps(j['f']),
      mentions: maps(j['m']),
      mentionsEveryone: j['me'] == true,
      reply: r is Map ? r.cast<String, dynamic>() : null,
      edit: j['n'] is num ? (j['n'] as num).toInt() : 0,
      type: v >= 2 && j['ty'] is String ? j['ty'] as String : null,
      media: media,
      gif: v >= 2 && g is Map ? g.cast<String, dynamic>() : null,
    );
  }
}

/// The caller's account row as recovery sees it (`e2ee:myAccount`).
class E2eeAccountRecovery {
  const E2eeAccountRecovery({
    required this.askPublic,
    required this.askVersion,
    this.wrappedAsk,
    this.wrappedAk,
  });

  final Uint8List askPublic;
  final int askVersion;

  /// ASK/AK wrapped under the recovery phrase, null until a device backed up.
  final Uint8List? wrappedAsk;
  final Uint8List? wrappedAk;

  bool get hasPhraseBackup => wrappedAsk != null;
}
