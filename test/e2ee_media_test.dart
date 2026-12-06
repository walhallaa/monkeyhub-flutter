import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:monkeyhub/e2ee/e2ee_media.dart';
import 'package:monkeyhub/e2ee/e2ee_rows.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart';
import 'package:monkeyhub/e2ee/e2ee_wire.dart';
import 'package:monkeyhub/media/video_file_cache.dart';
import 'package:monkeyhub/models/chat_message.dart';

import 'e2ee_fakes.dart';

/// Encrypted media (docs/design/e2ee.html 12): payload format, the segment
/// decrypt stream every media consumer fetches through, row shaping, and the
/// receive path into the existing media cache.

Uint8List _bytes(int n, [int seed = 7]) =>
    Uint8List.fromList([for (var i = 0; i < n; i++) (i * 31 + seed) & 0xff]);

/// Serves [blob] for any GET, in [chunk]-byte pieces, and records the requests.
class _BlobClient extends http.BaseClient {
  _BlobClient(this.blob, {this.chunk = 1000, this.status = 200, this.lie});
  Uint8List blob;
  final int chunk;
  final int status;
  final int? lie;
  final urls = <Uri>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    urls.add(request.url);
    Stream<List<int>> body() async* {
      for (var i = 0; i < blob.length; i += chunk) {
        yield blob.sublist(i, (i + chunk).clamp(0, blob.length));
      }
    }

    return http.StreamedResponse(body(), status,
        contentLength: lie ?? blob.length, request: request);
  }
}

E2eeMedia _media(FakeE2ee e, {String? url = 'https://s/blob'}) {
  final m = E2eeMedia.test(e2ee: e);
  m.resolveUrl = (id) async => url;
  return m;
}

Future<List<int>> _read(Stream<Uint8List> s) async {
  final out = <int>[];
  await for (final c in s) {
    out.addAll(c);
  }
  return out;
}

void main() {
  group('payload', () {
    test('text stays version 1; media is version 2 and round-trips', () {
      expect(const E2eePayload(text: 'hi').toJson()['v'], 1);
      final key = E2eeBlobKey(
        key: _bytes(32),
        plainLen: 12345,
        cipherSha256: _bytes(32, 3),
      );
      final p = E2eePayload(
        text: 'caption',
        type: 'video',
        media: E2eeMediaBlock(
          blob: key,
          mime: 'video/mp4',
          width: 640,
          height: 360,
          durationMs: 4200,
          fileName: 'clip.mp4',
          thumb: _bytes(900),
          poster: E2eeBlobKey(
            key: _bytes(32, 9),
            plainLen: 50,
            cipherSha256: _bytes(32, 4),
          ),
          spoiler: true,
        ),
      );
      expect(p.toJson()['v'], 2);
      final back = E2eePayload.tryDecode(p.encode())!;
      expect(back.type, 'video');
      expect(back.text, 'caption');
      final m = back.media!;
      expect(m.blob.key, key.key);
      expect(m.blob.plainLen, 12345);
      expect(m.blob.cipherSha256, key.cipherSha256);
      expect(m.mime, 'video/mp4');
      expect(m.width, 640);
      expect(m.durationMs, 4200);
      expect(m.fileName, 'clip.mp4');
      expect(m.thumb, _bytes(900));
      expect(m.poster!.plainLen, 50);
      expect(m.spoiler, isTrue);
    });

    test('an old version 1 payload still reads, with no media', () {
      final back = E2eePayload.tryDecode(
        utf8.encode('{"v":1,"t":"old","f":[{"type":"bold"}]}'),
      )!;
      expect(back.text, 'old');
      expect(back.media, isNull);
      expect(back.type, isNull);
      expect(back.formatting, hasLength(1));
    });

    test('a malformed media block makes the whole payload unreadable', () {
      expect(
        E2eePayload.tryDecode(utf8.encode(
            '{"v":2,"t":"","ty":"image","x":{"k":"AAAA","n":3,"h":"AAAA"}}')),
        isNull,
        reason: 'key and hash must be 32 bytes',
      );
      expect(
        E2eePayload.tryDecode(utf8.encode('{"v":2,"t":"","ty":"image","x":5}')),
        isNull,
      );
    });

    test('an oversized thumbnail is dropped, not trusted', () {
      final key = E2eeBlobKey(
        key: _bytes(32),
        plainLen: 1,
        cipherSha256: _bytes(32),
      );
      final j = E2eeMediaBlock(blob: key, thumb: _bytes(5000)).toJson();
      expect(E2eeMediaBlock.fromJson(j)!.thumb, isNull);
    });
  });

  group('decrypt stream', () {
    test('a multi-segment file round-trips from odd-sized chunks, and the id helpers hold',
        () async {
      final e = FakeE2ee();
      final m = _media(e);
      final plain = _bytes(150000);
      final sealed = await m.seal(plain);
      expect(sealed.blob.length, greaterThan(plain.length));
      m.register('st1', sealed.key);
      final c = _BlobClient(sealed.blob, chunk: 7777);
      final out = await _read(m.decryptStream('st1', client: c));
      expect(out, plain);
      expect(c.urls.single.toString(), 'https://s/blob');
      expect(E2eeMedia.idFor('st1'), 'e2ee-st1');
      expect(E2eeMedia.realIdOf('e2ee-st1'), 'st1');
      expect(E2eeMedia.urlFor('e2ee-st1'), 'e2ee-media:st1');
      expect(E2eeMedia.isMediaId('st1'), isFalse);
    });

    test('an empty file and a file of exactly one segment both work', () async {
      final e = FakeE2ee();
      final m = _media(e);
      for (final n in [0, 65536, 65537]) {
        final plain = _bytes(n);
        final sealed = await m.seal(plain);
        m.register('s$n', sealed.key);
        final out = await _read(
            m.decryptStream('s$n', client: _BlobClient(sealed.blob, chunk: 5000)));
        expect(out, plain, reason: '$n bytes');
      }
    });

    test('a wrong key fails authentication', () async {
      final e = FakeE2ee();
      final m = _media(e);
      final sealed = await m.seal(_bytes(1000));
      final wrong = E2eeBlobKey(
        key: Uint8List.fromList([0x6c, ...sealed.key.key.sublist(1)]),
        plainLen: sealed.key.plainLen,
        cipherSha256: sealed.key.cipherSha256,
      );
      m.register('st1', wrong);
      expect(
        _read(m.decryptStream('st1', client: _BlobClient(sealed.blob))),
        throwsA(isA<E2eeMediaException>()),
      );
    });

    test('a truncated blob is refused, whether or not the length was declared',
        () async {
      final e = FakeE2ee();
      final m = _media(e);
      final sealed = await m.seal(_bytes(200000));
      m.register('st1', sealed.key);
      final cut = sealed.blob.sublist(0, sealed.blob.length - 20000);
      // Honest length: caught up front.
      await expectLater(
        _read(m.decryptStream('st1', client: _BlobClient(cut))),
        throwsA(isA<E2eeMediaException>()),
      );
      // Length claimed to be right but the body ends early: caught at the end.
      await expectLater(
        _read(m.decryptStream('st1',
            client: _BlobClient(cut, lie: sealed.blob.length))),
        throwsA(isA<E2eeMediaException>()),
      );
    });

    test('a changed byte and a changed ciphertext hash are both refused', () async {
      final e = FakeE2ee();
      final m = _media(e);
      final sealed = await m.seal(_bytes(3000));
      final flipped = Uint8List.fromList(sealed.blob)..[20] ^= 1;
      m.register('st1', sealed.key);
      // The toy tag does not cover the body, so the hash is what catches this.
      await expectLater(
        _read(m.decryptStream('st1', client: _BlobClient(flipped))),
        throwsA(isA<E2eeMediaException>()),
      );
      final badHash = E2eeBlobKey(
        key: sealed.key.key,
        plainLen: sealed.key.plainLen,
        cipherSha256: Uint8List(32),
      );
      m.register('st2', badHash);
      await expectLater(
        _read(m.decryptStream('st2', client: _BlobClient(sealed.blob))),
        throwsA(isA<E2eeMediaException>()),
      );
    });

    test('unknown id, missing url and a bad status fail cleanly', () async {
      final e = FakeE2ee();
      final m = _media(e);
      final sealed = await m.seal(_bytes(10));
      await expectLater(
        _read(m.decryptStream('nope', client: _BlobClient(sealed.blob))),
        throwsA(isA<E2eeMediaException>()),
      );
      m.register('st1', sealed.key);
      final gone = _media(e, url: null)..register('st1', sealed.key);
      await expectLater(
        _read(gone.decryptStream('st1', client: _BlobClient(sealed.blob))),
        throwsA(isA<E2eeMediaException>()),
      );
      await expectLater(
        _read(m.decryptStream('st1',
            client: _BlobClient(sealed.blob, status: 404))),
        throwsA(isA<E2eeMediaException>()),
      );
    });

    test('the wrapped client answers e2ee-media: and passes other URLs through',
        () async {
      final e = FakeE2ee();
      final m = _media(e);
      final plain = _bytes(70000);
      final sealed = await m.seal(plain);
      m.register('st1', sealed.key);
      m.rawClient = () => _BlobClient(sealed.blob);
      final inner = _BlobClient(Uint8List.fromList([9, 9, 9]));
      final c = m.wrap(inner);
      final r = await c.get(Uri.parse('e2ee-media:st1'));
      expect(r.statusCode, 200);
      expect(r.bodyBytes, plain);
      expect(r.contentLength, plain.length);
      expect((await c.get(Uri.parse('e2ee-media:missing'))).statusCode, 404);
      expect(inner.urls, isEmpty, reason: 'the fake served the ciphertext, not inner');
      final other = await c.get(Uri.parse('https://x/y'));
      expect(other.bodyBytes, [9, 9, 9]);
    });

    test('the video cache stores PLAINTEXT from the encrypted blob', () async {
      final e = FakeE2ee();
      final m = _media(e);
      final plain = _bytes(130000, 11);
      final sealed = await m.seal(plain);
      m.register('vid1', sealed.key);
      m.rawClient = () => _BlobClient(sealed.blob, chunk: 9000);
      final dir = await Directory.systemTemp.createTemp('e2ee_vid');
      final cache = VideoFileCache.instance;
      cache.debugDir = dir;
      try {
        final path = await cache.resolve(
          'e2ee-vid1',
          () async => E2eeMedia.urlFor('e2ee-vid1'),
          client: m.wrap(http.Client()),
        );
        expect(await File(path).readAsBytes(), plain);
        expect(path, startsWith(dir.path));

        // A corrupt blob never leaves a file behind.
        final bad = Uint8List.fromList(sealed.blob)..[sealed.blob.length - 1] ^= 1;
        m.register('vid2', sealed.key);
        m.rawClient = () => _BlobClient(bad);
        await expectLater(
          cache.resolve(
            'e2ee-vid2',
            () async => E2eeMedia.urlFor('e2ee-vid2'),
            client: m.wrap(http.Client()),
          ),
          throwsA(anything),
        );
        expect(
          dir.listSync().map((f) => f.path.split('/').last),
          isNot(anyElement(startsWith('e2ee-vid2'))),
        );
      } finally {
        await cache.clear();
        cache.debugDir = null;
        if (dir.existsSync()) await dir.delete(recursive: true);
      }
    });
  });

  group('seal', () {
    test('the blob never contains the plaintext and a fresh key is used each time',
        () async {
      final e = FakeE2ee();
      final m = _media(e);
      final plain = Uint8List.fromList(utf8.encode('TOP SECRET PHOTO BYTES' * 50));
      final a = await m.seal(plain);
      final b = await m.seal(plain);
      expect(String.fromCharCodes(a.blob), isNot(contains('TOP SECRET')));
      expect(a.key.key, isNot(b.key.key));
      expect(a.key.plainLen, plain.length);
      expect(a.key.cipherSha256, Uint8List.fromList(sha256.convert(a.blob).bytes));
    });

    test('a file over the cap is refused before any crypto', () async {
      final e = FakeE2ee();
      final m = _media(e);
      await expectLater(
        m.seal(Uint8List(E2eeMedia.maxSealBytes + 1)),
        throwsA(isA<E2eeMediaException>()),
      );
      expect(e.mediaEncrypts, 0);
    });
  });

  group('rows', () {
    late E2eeRows rows;
    late E2eeService svc;

    setUp(() async {
      E2eeMedia.instance.clear();
      final r = await readyDm();
      svc = r.$3;
      rows = E2eeRows(service: () => svc, couldntDecrypt: () => 'COULDNT');
    });

    Future<Map<String, dynamic>> shaped(
      E2eePayload p, {
      String type = 'image',
      Map<String, dynamic> extra = const {},
    }) async {
      // The fake's "cipher" is the payload XOR 0x5a behind a 2 byte tag.
      final ct = Uint8List.fromList(
          [0xAA, 2, ...p.encode().map((x) => x ^ 0x5a)]);
      final row = {...ctRow(ct), 'type': type, ...extra};
      return (await rows.shapeAll([row])).single;
    }

    E2eeBlobKey key([int seed = 1]) => E2eeBlobKey(
          key: _bytes(32, seed),
          plainLen: 4000,
          cipherSha256: _bytes(32, seed + 1),
        );

    test('a photo becomes synthetic ids, real size, dimensions and an inline thumb',
        () async {
      final out = await shaped(
        E2eePayload(
          text: 'look',
          type: 'image',
          media: E2eeMediaBlock(
            blob: key(),
            mime: 'image/jpeg',
            width: 800,
            height: 600,
            thumb: _bytes(300),
          ),
        ),
        extra: {'mediaStorageId': 'realBlob', 'fileSize': 4096},
      );
      expect(out['type'], 'image');
      expect(out['content'], 'look');
      expect(out['mediaStorageId'], 'e2ee-realBlob');
      expect(out['mediaWidth'], 800);
      expect(out['fileSize'], 4000, reason: 'the person sees the real size');
      expect(out.containsKey('ct'), isFalse);
      expect(E2eeMedia.instance.knows('e2ee-realBlob'), isTrue);
      expect(E2eeMedia.instance.thumbFor('e2ee-realBlob'), _bytes(300));
      final m = ChatMessage.fromJson(out);
      expect(m.mediaStorageId, 'e2ee-realBlob');
      expect(m.mediaWidth, 800);
    });

    test('a video keeps its encrypted poster; a file keeps name, mime and length',
        () async {
      final v = await shaped(
        E2eePayload(
          text: '',
          type: 'video',
          media: E2eeMediaBlock(
            blob: key(),
            durationMs: 9000,
            poster: key(5),
            thumb: _bytes(100),
          ),
        ),
        type: 'video',
        extra: {'mediaStorageId': 'vid', 'posterStorageId': 'pst'},
      );
      expect(v['posterStorageId'], 'e2ee-pst');
      expect(v['mediaDurationMs'], 9000);
      expect(E2eeMedia.instance.thumbFor('e2ee-pst'), _bytes(100));
      final f = await shaped(
        E2eePayload(
          text: '',
          type: 'file',
          media: E2eeMediaBlock(blob: key(7), fileName: 'plan.pdf', mime: 'application/pdf'),
        ),
        type: 'file',
        extra: {'mediaStorageId': 'doc'},
      );
      expect(f['fileName'], 'plan.pdf');
      expect(f['mimeType'], 'application/pdf');
    });

    test('the sender declared type beats the server hint', () async {
      final out = await shaped(
        E2eePayload(
          text: '',
          type: 'audio',
          media: E2eeMediaBlock(blob: key(), durationMs: 3000),
        ),
        type: 'image',
        extra: {'mediaStorageId': 'a1'},
      );
      expect(out['type'], 'audio');
    });

    test('a media row with no blob id, or a payload without media, is neutral',
        () async {
      final noBlob = await shaped(
        E2eePayload(text: '', type: 'image', media: E2eeMediaBlock(blob: key())),
      );
      expect(noBlob['type'], 'text');
      expect(noBlob['content'], 'COULDNT');
      final noMedia = await shaped(const E2eePayload(text: 'x'),
          extra: {'mediaStorageId': 'zzz'});
      expect(noMedia['content'], 'COULDNT');
      expect(noMedia.containsKey('mediaStorageId'), isFalse);
    });

    test('a GIF is read from ct and its host is checked by the reader', () async {
      final ok = await shaped(
        const E2eePayload(
          text: '',
          type: 'gif',
          gif: {'s': 'klipy', 'u': 'https://static.klipy.com/a.gif', 'w': 200, 'ht': 100},
        ),
        type: 'gif',
      );
      expect(ok['type'], 'gif');
      expect(ok['mediaUrl'], 'https://static.klipy.com/a.gif');
      final evil = await shaped(
        const E2eePayload(
          text: '',
          type: 'gif',
          gif: {'u': 'https://evil.example/a.gif'},
        ),
        type: 'gif',
      );
      expect(evil['content'], 'COULDNT');
      expect(E2eeRows.isKlipyUrl('http://klipy.com/a'), isFalse);
      expect(E2eeRows.isKlipyUrl('https://klipy.com.evil.io/a'), isFalse);
      expect(E2eeRows.isKlipyUrl('https://a.klipy.com/a'), isTrue);
    });

    test('a pack sticker keeps its public refs; the row has no media id',
        () async {
      final out = await shaped(
        const E2eePayload(text: '', type: 'sticker'),
        type: 'sticker',
        extra: {'stickerId': 'stk', 'stickerStorageId': 'stkBlob', 'stickerFormat': 'image'},
      );
      expect(out['type'], 'sticker');
      expect(out['stickerId'], 'stk');
      expect(out['stickerStorageId'], 'stkBlob');
    });

    test('with the setting off the same row is the neutral line, no ids', () async {
      final off = E2eeRows(service: () => null, couldntDecrypt: () => 'COULDNT');
      final p = E2eePayload(
        text: 'x',
        type: 'image',
        media: E2eeMediaBlock(blob: key()),
      );
      final ct = Uint8List.fromList([0xAA, 2, ...p.encode().map((x) => x ^ 0x5a)]);
      final out = off.shape({
        ...ctRow(ct),
        'type': 'image',
        'mediaStorageId': 'realBlob',
      });
      expect(out['content'], 'COULDNT');
      expect(out.containsKey('mediaStorageId'), isFalse);
      expect(E2eeMedia.instance.knows('realBlob'), isFalse);
    });
  });
}
