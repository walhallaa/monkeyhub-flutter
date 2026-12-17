import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:monkeyhub/backend/convex_client.dart';
import 'package:monkeyhub/data/cache_store.dart';
import 'package:monkeyhub/data/chat_repository.dart';
import 'package:monkeyhub/e2ee/e2ee_media.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart' show E2eeRoomState;
import 'package:monkeyhub/e2ee/e2ee_wire.dart';
import 'package:monkeyhub/models/chat_message.dart';
import 'package:monkeyhub/models/chat_room.dart';
import 'package:monkeyhub/models/chat_user.dart';
import 'package:monkeyhub/models/enums.dart';
import 'package:monkeyhub/models/expression_item.dart';
import 'package:monkeyhub/models/friend_request.dart';

import 'e2ee_fakes.dart';

/// The repository's E2EE seams (docs/design/e2ee.html 5): with the setting off
/// nothing changes and no E2EE call is made; with it on, an encrypted room
/// sends through `sendEncrypted` only and reads decrypt once.

class _FakeSub extends Fake implements Subscription {
  @override
  void cancel() {}
}

class _FakeCv extends Fake implements ConvexBackend {
  final Map<String, void Function(dynamic)> feeds = {};

  @override
  Future<Subscription> subscribe(
    String name,
    Map<String, dynamic> params, {
    required void Function(dynamic) onData,
    void Function(Object error)? onError,
  }) async {
    feeds[name] = onData;
    if (name == 'messages:list') {
      unawaited(Future<void>.delayed(Duration.zero, () => onData(const [])));
    }
    return _FakeSub();
  }

  @override
  bool get isConnected => true;

  @override
  Stream<bool> get connectionState => const Stream<bool>.empty();
}

class _Api extends FakeE2eeApi {
  final List<String?> plaintextSends = [];

  /// Where `UploadService` PUTs bodies; set by the tests that upload.
  String uploadUrl = 'http://127.0.0.1:1/none';
  final List<Map<String, dynamic>> plaintextMedia = [];

  @override
  Future<String> generateUploadUrl() async => uploadUrl;

  @override
  Future<String> sendMessage({
    required String roomId,
    required String userId,
    required String content,
    MessageType type = MessageType.text,
    String? clientId,
    // The remaining named arguments are never read here.
    dynamic mediaStorageId,
    dynamic mediaWidth,
    dynamic mediaHeight,
    dynamic mediaSpoiler,
    dynamic fileName,
    dynamic fileSize,
    dynamic mimeType,
    dynamic mediaDurationMs,
    dynamic posterStorageId,
    dynamic linkPreview,
    dynamic senderName,
    dynamic replyToId,
    dynamic replyToAlbum,
    dynamic replyAlbumCount,
    dynamic albumId,
    dynamic viewOnce,
    dynamic mentionedUserIds,
    dynamic mentionsEveryone,
    dynamic latitude,
    dynamic longitude,
    dynamic locationAccuracyM,
    dynamic liveDurationMs,
    dynamic formatting,
    dynamic expression,
    dynamic whisperTo,
  }) async {
    plaintextSends.add(clientId);
    plaintextMedia.add({'mediaStorageId': mediaStorageId, 'type': type});
    return 'server_plain';
  }

  @override
  Future<DateTime> serverNow() async => DateTime.now();
  @override
  Future<List<ChatRoom>> listUserRooms(String userId) async => const [];
  @override
  Future<List<ChatUser>> listFriends(String userId) async => const [];
  @override
  Future<List<FriendRequest>> listIncomingDirectRequests(String userId) async =>
      const [];
  @override
  Future<List<FriendRequest>> listOutgoingDirectRequests(String userId) async =>
      const [];
  @override
  Future<String> ensureSavedMessagesRoom({required String userId}) async => '';
  @override
  Future<List<ChatMessage>> listMessages({
    required String roomId,
    int limit = 100,
    String? viewerUserId,
  }) async =>
      throw StateError('offline');
  @override
  Future<void> markRoomRead({
    required String roomId,
    required String userId,
    DateTime? upTo,
  }) async {}
  @override
  Future<void> clearTyping({
    required String roomId,
    required String userId,
  }) async {}
}

/// Serves a recorded ciphertext for any GET.
class _Replay extends http.BaseClient {
  _Replay(this.blob);
  final Uint8List blob;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(Stream.value(blob), 200,
          contentLength: blob.length, request: request);
}

Future<void> _until(bool Function() ok) async {
  for (var i = 0; i < 400 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(ok(), isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('e2ee_repo');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tmp.path,
    );
  });
  tearDownAll(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });
  setUp(CacheStore.instance.discardPendingWrites);

  test('setting off: a send is the plaintext path, and no E2EE call is made',
      () async {
    final api = _Api();
    final repo = ChatRepository(api: api, cv: _FakeCv());
    await repo.attach('e2ee_off');
    await repo.sendText('r1', 'hello');
    expect(api.plaintextSends, hasLength(1));
    expect(api.calls, isEmpty, reason: 'no e2ee:* or e2eeRooms:* call at all');
    expect(repo.isE2eeRoom('r1'), isFalse);
    await repo.detach();
  });

  test('setting off: a ciphertext row reads as the neutral line, never raw bytes',
      () async {
    final api = _Api();
    final cv = _FakeCv();
    final repo = ChatRepository(api: api, cv: cv);
    await repo.attach('e2ee_off2');
    await repo.openRoom('r1', owner: Object());
    final row = ctRow(makeCt('x'), id: 'm1');
    cv.feeds['messages:list']!([row]);
    final m = repo.messagesFor('r1').single;
    expect(m.content, "Couldn't decrypt this message");
    expect(m.type, MessageType.text);
    expect(api.calls, isEmpty);
    // Known as encrypted, so a later send can never go out as plaintext.
    expect(repo.isE2eeRoom('r1'), isTrue);
    await repo.sendText('r1', 'oops');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(api.plaintextSends, isEmpty);
    expect(repo.messagesFor('r1').last.status, MessageStatus.error);
    await repo.detach();
  });

  test('setting on: an encrypted DM sends through sendEncrypted only', () async {
    final e = FakeE2ee();
    final api = _Api();
    final service = makeService(e, api);
    final repo = ChatRepository(api: api, cv: _FakeCv(), e2ee: service);
    await repo.attach('me');
    await repo.sendText('r1', 'the real text');
    await _until(() => api.sent.any((m) => m.containsKey('ct')));
    expect(api.plaintextSends, isEmpty);
    final sent = api.sent.firstWhere((m) => m.containsKey('ct'));
    expect(String.fromCharCodes(sent['ct'] as Uint8List),
        isNot(contains('the real text')));
    await _until(
        () => repo.messagesFor('r1').single.status == MessageStatus.sent);
    expect(repo.isE2eeRoom('r1'), isTrue);
    await repo.detach();
  });

  test('setting on: a failed encrypt is a failed bubble, never a plaintext send',
      () async {
    final e = FakeE2ee();
    final api = _Api()..groupRef = E2eeGroupRef(groupId: 'g1', epoch: 1);
    final service = makeService(e, api);
    api.eligibility = const E2eeDmEligibility(
      eligible: true,
      alreadyE2ee: true,
      hasGroup: true,
    );
    // The room is encrypted, but this device holds no group for it.
    final repo = ChatRepository(api: api, cv: _FakeCv(), e2ee: service);
    await repo.attach('me');
    await repo.sendText('r1', 'x');
    await _until(
        () => repo.messagesFor('r1').single.status == MessageStatus.error);
    expect(api.plaintextSends, isEmpty);
    expect(api.sent.where((m) => m.containsKey('ct')), isEmpty);
    await repo.detach();
  });

  test('setting on: a live delivery decrypts once, off the delivery path',
      () async {
    final e = FakeE2ee();
    final api = _Api();
    final service = makeService(e, api);
    expect(await service.prepareRoom('r1'), E2eeRoomState.encrypted);
    final cv = _FakeCv();
    final repo = ChatRepository(api: api, cv: cv, e2ee: service);
    await repo.attach('me');
    await repo.openRoom('r1', owner: Object());
    // Let the fake's own empty first delivery land before playing the server.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final row = ctRow(makeCt('hi there'), id: 'm1', at: 5);
    cv.feeds['messages:list']!([row]);
    // The first paint is the placeholder, not the bytes.
    expect(repo.messagesFor('r1').single.content, isNot(contains('hi there')));
    await _until(() => repo.messagesFor('r1').single.content == 'hi there');
    expect(e.decryptCalls, 1);
    // A reaction refires the same window: still one decrypt.
    cv.feeds['messages:list']!([row]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(repo.messagesFor('r1').single.content, 'hi there');
    expect(e.decryptCalls, 1);
    await repo.detach();
  });

  group('media', () {
    late HttpServer server;
    late List<Uint8List> bodies;

    setUp(() async {
      HttpOverrides.global = null;
      bodies = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final b = BytesBuilder();
        await for (final c in req) {
          b.add(c);
        }
        bodies.add(b.toBytes());
        req.response
          ..statusCode = 200
          ..write('{"storageId":"st${bodies.length}"}');
        await req.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    Uint8List png() {
      final im = img.Image(width: 120, height: 80);
      img.fill(im, color: img.ColorRgb8(200, 30, 60));
      return Uint8List.fromList(img.encodePng(im));
    }

    bool contains(Uint8List hay, List<int> needle) {
      outer:
      for (var i = 0; i + needle.length <= hay.length; i++) {
        for (var j = 0; j < needle.length; j++) {
          if (hay[i + j] != needle[j]) continue outer;
        }
        return true;
      }
      return false;
    }

    test('encrypted DM: a photo uploads ONLY ciphertext; ct carries the key',
        () async {
      final e = FakeE2ee();
      final api = _Api()..uploadUrl = 'http://127.0.0.1:${server.port}/up';
      final service = makeService(e, api);
      final repo = ChatRepository(api: api, cv: _FakeCv(), e2ee: service);
      E2eeMedia.instance.e2ee = e;
      await repo.attach('me');
      final photo = png();
      await repo.sendMediaLocal(
        roomId: 'r1',
        bytes: photo,
        contentType: 'image/png',
        type: MessageType.image,
        mediaWidth: 120,
        mediaHeight: 80,
        caption: 'cap',
      );
      await _until(() => api.sent.any((m) => m.containsKey('ct')));
      expect(api.plaintextSends, isEmpty);
      expect(api.plaintextMedia, isEmpty);
      expect(bodies, hasLength(1));
      // What went over the wire is the sealed blob, not the picture.
      expect(bodies.single, isNot(photo));
      expect(contains(bodies.single, photo.sublist(0, 24)), isFalse,
          reason: 'no plaintext window in the upload');
      expect(e.mediaEncrypts, 1);

      final sent = api.sent.firstWhere((m) => m.containsKey('ct'));
      expect(sent['type'], 'image');
      expect(sent['mediaStorageId'], 'st1');
      expect(sent['fileSize'], bodies.single.length,
          reason: 'the quota counts the stored ciphertext');
      // The server-visible ct does not contain the key; opened, it does.
      final ct = sent['ct'] as Uint8List;
      final payload =
          E2eePayload.tryDecode([for (final x in ct.skip(2)) x ^ 0x5a])!;
      expect(payload.type, 'image');
      expect(payload.text, 'cap');
      final m = payload.media!;
      expect(m.width, 120);
      expect(m.blob.plainLen, photo.length);
      expect(m.thumb, isNotNull, reason: 'a micro-preview rides inside ct');
      expect(m.thumb!.length, lessThanOrEqualTo(E2eeMediaBlock.maxThumbBytes));
      // And the uploaded blob opens with exactly that key.
      final media = E2eeMedia.test(e2ee: e)
        ..resolveUrl = (_) async => 'http://127.0.0.1:${server.port}/get';
      media.register('st1', m.blob);
      final inner = _Replay(bodies.single);
      final plain = <int>[];
      await for (final c in media.decryptStream('st1', client: inner)) {
        plain.addAll(c);
      }
      expect(plain, photo);
      await repo.detach();
    });

    test('encrypted DM: a video poster is sealed too and has its own key',
        () async {
      final e = FakeE2ee();
      final api = _Api()..uploadUrl = 'http://127.0.0.1:${server.port}/up';
      final repo =
          ChatRepository(api: api, cv: _FakeCv(), e2ee: makeService(e, api));
      await repo.attach('me');
      final video = Uint8List.fromList(List.generate(5000, (i) => i & 0xff));
      final poster = png();
      await repo.sendMediaLocal(
        roomId: 'r1',
        bytes: video,
        contentType: 'video/mp4',
        type: MessageType.video,
        posterBytes: poster,
        mediaDurationMs: 4000,
      );
      await _until(() => api.sent.any((m) => m.containsKey('ct')));
      expect(bodies, hasLength(2), reason: 'poster, then video');
      expect(contains(bodies[0], poster.sublist(0, 24)), isFalse);
      expect(contains(bodies[1], video.sublist(0, 24)), isFalse);
      final sent = api.sent.firstWhere((m) => m.containsKey('ct'));
      expect(sent['posterStorageId'], 'st1');
      expect(sent['mediaStorageId'], 'st2');
      final ct = sent['ct'] as Uint8List;
      final p = E2eePayload.tryDecode([for (final x in ct.skip(2)) x ^ 0x5a])!;
      expect(p.media!.poster, isNotNull);
      expect(p.media!.poster!.key, isNot(p.media!.blob.key));
      expect(p.media!.durationMs, 4000);
      await repo.detach();
    });

    test('encrypted DM: a file and a voice note go out sealed', () async {
      final e = FakeE2ee();
      final api = _Api()..uploadUrl = 'http://127.0.0.1:${server.port}/up';
      final repo =
          ChatRepository(api: api, cv: _FakeCv(), e2ee: makeService(e, api));
      await repo.attach('me');
      final doc = Uint8List.fromList(List.generate(3000, (i) => (i * 7) & 0xff));
      await repo.sendMediaLocal(
        roomId: 'r1',
        bytes: doc,
        contentType: 'application/pdf',
        type: MessageType.file,
        fileName: 'plan.pdf',
        fileSize: doc.length,
      );
      await repo.sendMediaLocal(
        roomId: 'r1',
        bytes: Uint8List.fromList(List.generate(2000, (i) => (i * 3) & 0xff)),
        contentType: 'audio/mp4',
        type: MessageType.audio,
        mediaDurationMs: 7000,
      );
      List<Map<String, Object?>> posted() =>
          [for (final m in api.sent) if (m['type'] != null) m];
      await _until(() => posted().length == 2);
      expect(api.plaintextMedia, isEmpty);
      expect([for (final m in posted()) m['type']], ['file', 'audio']);
      final ct = posted().first['ct'] as Uint8List;
      final p = E2eePayload.tryDecode([for (final x in ct.skip(2)) x ^ 0x5a])!;
      expect(p.media!.fileName, 'plan.pdf');
      expect(p.media!.mime, 'application/pdf');
      await repo.detach();
    });

    test('encrypted DM: a KLIPY GIF travels inside ct, a pack sticker by id',
        () async {
      final e = FakeE2ee();
      final api = _Api();
      final repo =
          ChatRepository(api: api, cv: _FakeCv(), e2ee: makeService(e, api));
      await repo.attach('me');
      final gif = ExpressionItem(
        kind: ExpressionKind.gif,
        source: ExpressionSource.klipy,
        url: 'https://static.klipy.com/a.gif',
        previewUrl: 'https://static.klipy.com/a.webp',
        width: 200,
        height: 100,
      );
      await repo.sendExpression('r1', gif);
      await _until(() => api.sent.any((m) => m.containsKey('ct')));
      var sent = api.sent.last;
      expect(sent['type'], 'gif');
      expect(sent['mediaStorageId'], isNull);
      final p = E2eePayload.tryDecode(
          [for (final x in (sent['ct'] as Uint8List).skip(2)) x ^ 0x5a])!;
      expect(p.gif!['u'], 'https://static.klipy.com/a.gif');
      expect(api.plaintextSends, isEmpty);
      await repo.detach();
    });

    test('encrypted DM: an already-uploaded plaintext blob is never referenced',
        () async {
      final e = FakeE2ee();
      final api = _Api();
      final repo =
          ChatRepository(api: api, cv: _FakeCv(), e2ee: makeService(e, api));
      await repo.attach('me');
      // A send that names a storage id but carries no sealed upload (a forward,
      // or a send restored from the outbox after the key was lost).
      await repo.sendMedia(
        roomId: 'r1',
        storageId: 'plainBlob',
        type: MessageType.image,
      );
      await _until(
          () => repo.messagesFor('r1').single.status == MessageStatus.error);
      expect(api.sent.where((m) => m.containsKey('ct')), isEmpty);
      expect(api.plaintextSends, isEmpty);
      expect(repo.messagesFor('r1').single.mediaStorageId, isNull,
          reason: 'the ids are dropped so a retry cannot post them');
      await repo.detach();
    });

    test('setting off: a photo uploads exactly as before (plaintext, no E2EE call)',
        () async {
      final api = _Api()..uploadUrl = 'http://127.0.0.1:${server.port}/up';
      final repo = ChatRepository(api: api, cv: _FakeCv());
      await repo.attach('e2ee_off_media');
      final photo = png();
      await repo.sendMediaLocal(
        roomId: 'r1',
        bytes: photo,
        contentType: 'image/png',
        type: MessageType.image,
      );
      await _until(() => api.plaintextSends.isNotEmpty);
      expect(bodies.single, photo, reason: 'the unchanged path uploads the file itself');
      expect(api.plaintextMedia.single['mediaStorageId'], 'st1');
      expect(api.calls, isEmpty);
      await repo.detach();
    });
  });

  test('E2eeWire bytes are what the API layer sends', () {
    expect(E2eeWire.bytes([1, 2, 3]), {r'$bytes': 'AQID'});
  });
}
