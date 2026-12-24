import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/chat_api.dart';
import 'package:monkeyhub/contacts/contact_key.dart';
import 'package:monkeyhub/contacts/contact_sync.dart';
import 'package:monkeyhub/contacts/device_contacts.dart';
import 'package:monkeyhub/data/chat_repository.dart';
import 'package:monkeyhub/models/chat_user.dart';
import 'package:monkeyhub/models/friend_request.dart';

/// An address book, a disk and a server for contact sync, all in memory.
class FakeDeviceContacts extends DeviceContacts {
  ContactsAccess access = ContactsAccess.granted;
  List<DeviceContact> people = const [];
  @override
  bool get supported => true;
  @override
  Future<ContactsAccess> status() async => access;
  @override
  Future<ContactsAccess> request() async => access;
  @override
  Future<List<DeviceContact>?> read() async => people;
}

class FakeContactStore extends ContactSyncStore {
  final Map<String, Map<String, dynamic>?> disk = {};
  @override
  Future<Map<String, dynamic>?> load(String userId) async => disk[userId];
  @override
  Future<void> save(String userId, Map<String, dynamic>? state) async =>
      disk[userId] = state;
}

class FakeContactApi extends Fake implements ChatApi {
  final Map<String, ChatUser> accounts = {};
  final List<List<String>> asked = [];
  final List<bool> sharing = [];
  bool sharedElsewhere = true, offline = false, findable = true;

  void add(String email, String id, String username) =>
      accounts[contactKey(email)!] =
          ChatUser(id: id, username: username, name: username);

  @override
  Future<bool> setContactSharing(bool on) async {
    if (offline) throw StateError('offline');
    sharing.add(on);
    return findable;
  }

  @override
  Future<List<ContactHit>?> matchContacts(List<String> keys) async {
    if (offline) throw StateError('offline');
    asked.add(keys);
    if (!sharedElsewhere) return null;
    return [
      for (final k in keys)
        if (accounts[k] case final u?) (key: k, user: u),
    ];
  }
}

class FakeContactRepo extends ChangeNotifier implements ChatRepository {
  @override
  String? get userId => 'me';
  @override
  List<ChatUser> friends = [];
  @override
  List<FriendRequest> incomingRequests = [];
  @override
  List<FriendRequest> outgoingRequests = [];
  @override
  FriendRequest? incomingRequestFrom(String userId) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
