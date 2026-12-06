import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/convex_client.dart';
import 'package:monkeyhub/data/cache_store.dart';
import 'package:monkeyhub/data/chat_repository.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart' show E2eeRoomState;
import 'package:monkeyhub/e2ee/e2ee_wire.dart';
import 'package:monkeyhub/models/chat_message.dart';
import 'package:monkeyhub/models/chat_room.dart';
import 'package:monkeyhub/models/chat_user.dart';
import 'package:monkeyhub/models/enums.dart';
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
  }) async {
    plaintextSends.add(clientId);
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

  test('E2eeWire bytes are what the API layer sends', () {
    expect(E2eeWire.bytes([1, 2, 3]), {r'$bytes': 'AQID'});
  });
}
