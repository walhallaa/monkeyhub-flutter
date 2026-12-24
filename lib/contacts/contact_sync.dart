import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../backend/chat_api.dart';
import '../data/cache_store.dart';
import '../models/chat_user.dart';
import 'contact_key.dart';
import 'device_contacts.dart';

/// Somebody in the address book who is on MonkeyHub and shares too.
class ContactMatch {
  const ContactMatch({required this.user, required this.contactName});

  final ChatUser user;

  /// What this device's owner calls them.
  final String contactName;
}

/// What the server answered for one key.
typedef ContactHit = ({String key, ChatUser user});

/// Turning contact sync on ended as.
enum ContactSyncResult { on, denied, failed }

/// Contact sync (docs/design/contact-sync.md): the address book matched against
/// accounts that also turned it on.
///
/// Names stay on the device. The server is sent hashes of emails, and only when
/// they changed or a day has passed; the answer is cached per account on disk,
/// so opening a list costs it nothing. Searching is all in memory.
class ContactSync extends ChangeNotifier {
  ContactSync({
    DeviceContacts device = const DeviceContacts(),
    ContactSyncStore store = const ContactSyncStore(),
    DateTime Function() now = DateTime.now,
  })  : _device = device,
        _store = store,
        _now = now;

  static final ContactSync instance = ContactSync();

  /// As the server caps one call, and how many this app will spend on a sync.
  static const int keysPerCall = 500;
  static const int maxKeys = 2000;
  static const Duration maxAge = Duration(days: 1);

  /// How soon an address book already read is worth reading again.
  static const Duration _rereadAfter = Duration(minutes: 10);

  final DeviceContacts _device;
  final ContactSyncStore _store;
  final DateTime Function() _now;

  String? _userId;
  bool _on = false;
  bool _findable = true;
  bool _denied = false;
  bool _syncing = false;
  String? _fingerprint;
  DateTime? _matchedAt;
  DateTime? _readAt;
  List<ContactHit> _hits = const [];
  List<DeviceContact> _contacts = const [];
  List<ContactMatch> _matches = const [];
  List<DeviceContact> _others = const [];
  Map<String, String> _names = const {};
  Future<void>? _opening;

  bool get supported => _device.supported;
  bool get on => _on;

  /// Others can find this account. False with no usable sign-in email.
  bool get findable => _findable;

  /// On, but the system permission was taken away since.
  bool get denied => _on && _denied;
  bool get syncing => _syncing;

  /// Contacts on MonkeyHub, by contact name.
  List<ContactMatch> get matches => _matches;

  /// Everyone else in the address book, in the device's order.
  List<DeviceContact> get others => _others;

  /// What the address book calls [userId], or null.
  String? nameFor(String userId) => _names[userId];

  /// Loads [userId]'s state and refreshes it if it is due. Cheap to call from
  /// every screen that shows people: one read of a small file, once.
  Future<void> open(String? userId, ChatApi api) {
    if (!supported || userId == null || userId.isEmpty) return Future.value();
    if (_userId != userId) {
      _reset(userId);
      _opening = _load(userId);
    }
    return _opening!.then((_) {
      if (_userId == userId && _on) return refresh(api);
    });
  }

  /// Forgets the account in memory; its file goes with the account's cache.
  void clear() {
    _reset(null);
    notifyListeners();
  }

  void _reset(String? userId) {
    _userId = userId;
    _on = false;
    _findable = true;
    _denied = false;
    _syncing = false;
    _fingerprint = null;
    _matchedAt = null;
    _readAt = null;
    _hits = const [];
    _contacts = const [];
    _opening = null;
    _derive();
  }

  Future<void> _load(String userId) async {
    final j = await _store.load(userId);
    if (_userId != userId || j == null) return;
    _on = j['on'] == true;
    _findable = j['findable'] != false;
    _fingerprint = j['fingerprint'] as String?;
    final at = j['matchedAt'];
    _matchedAt = at is num ? DateTime.fromMillisecondsSinceEpoch(at.toInt()) : null;
    _hits = [
      for (final h in (j['hits'] as List? ?? const []))
        if (h is Map)
          (
            key: h['key'].toString(),
            user: ChatUser.fromJson(h.cast<String, dynamic>()),
          ),
    ];
    notifyListeners();
  }

  Future<void> _save() async {
    final userId = _userId;
    if (userId == null) return;
    await _store.save(userId, {
      'on': _on,
      'findable': _findable,
      'fingerprint': _fingerprint,
      'matchedAt': _matchedAt?.millisecondsSinceEpoch,
      'hits': [
        for (final h in _hits)
          {
            'key': h.key,
            '_id': h.user.id,
            'username': h.user.username,
            'name': h.user.name,
            'avatarStorageId': ?h.user.avatarStorageId,
          },
      ],
    });
  }

  /// Asks the system, then the server, then matches.
  Future<ContactSyncResult> turnOn(ChatApi api) async {
    final userId = _userId;
    if (userId == null) return ContactSyncResult.failed;
    if (await _device.request() != ContactsAccess.granted) {
      return ContactSyncResult.denied;
    }
    try {
      final findable = await api.setContactSharing(true);
      if (_userId != userId) return ContactSyncResult.failed;
      _on = true;
      _denied = false;
      _findable = findable;
      notifyListeners();
      await _save();
    } catch (e) {
      debugPrint('[contacts] turnOn: $e');
      return ContactSyncResult.failed;
    }
    await refresh(api, force: true);
    return ContactSyncResult.on;
  }

  /// Off everywhere: nobody finds this account by email, and the other devices
  /// follow on their next match. False when the server could not be told, in
  /// which case it stays on rather than pretending.
  Future<bool> turnOff(ChatApi api) async {
    final userId = _userId;
    try {
      await api.setContactSharing(false);
    } catch (e) {
      debugPrint('[contacts] turnOff: $e');
      return false;
    }
    if (_userId == userId) await _forget();
    return true;
  }

  Future<void> _forget() async {
    final userId = _userId;
    _reset(userId);
    _opening = Future.value();
    notifyListeners();
    if (userId != null) await _store.save(userId, null);
  }

  /// Reads the address book, and asks the server only if its emails changed,
  /// the last answer is a day old, or [force].
  Future<void> refresh(ChatApi api, {bool force = false}) async {
    final userId = _userId;
    if (userId == null || !_on || _syncing) return;
    final readAt = _readAt;
    if (!force && readAt != null && _now().difference(readAt) < _rereadAfter) {
      return;
    }
    _syncing = true;
    notifyListeners();
    try {
      final access = await _device.status();
      if (_userId != userId) return;
      _denied = access != ContactsAccess.granted;
      final contacts = _denied ? null : await _device.read();
      if (_userId != userId || contacts == null) return;
      _readAt = _now();
      _contacts = contacts;
      _derive();
      notifyListeners();

      final keys = _keysOf(contacts);
      final fingerprint = sha256.convert(utf8.encode(keys.join())).toString();
      final at = _matchedAt;
      final due = force ||
          fingerprint != _fingerprint ||
          at == null ||
          _now().difference(at) >= maxAge;
      if (!due) return;

      final hits = <ContactHit>[];
      // Even with no emails at all, one call: it also says whether another
      // device turned this off.
      for (var i = 0; i == 0 || i < keys.length; i += keysPerCall) {
        final page = keys.skip(i).take(keysPerCall).toList();
        final found = await api.matchContacts(page);
        if (_userId != userId || !_on) return;
        if (found == null) {
          await _forget();
          return;
        }
        hits.addAll(found);
      }
      _hits = hits;
      _fingerprint = fingerprint;
      _matchedAt = _now();
      _derive();
      await _save();
    } catch (e) {
      // The last answer stands; the next open tries again.
      debugPrint('[contacts] refresh: $e');
    } finally {
      if (_userId == userId) {
        _syncing = false;
        notifyListeners();
      }
    }
  }

  /// Sorted, so the same address book always reads as the same fingerprint.
  static List<String> _keysOf(List<DeviceContact> contacts) {
    final keys = <String>{
      for (final c in contacts)
        for (final e in c.emails) ?contactKey(e),
    }.toList()
      ..sort();
    return keys.length > maxKeys ? keys.sublist(0, maxKeys) : keys;
  }

  /// Joins the answer with the names on this device. A match whose card is gone
  /// drops out, and one person on two cards appears once.
  void _derive() {
    final usersByKey = <String, List<ChatUser>>{};
    for (final h in _hits) {
      (usersByKey[h.key] ??= []).add(h.user);
    }
    final names = <String, String>{};
    final matches = <ContactMatch>[];
    final others = <DeviceContact>[];
    for (final c in _contacts) {
      var known = false;
      if (usersByKey.isNotEmpty) {
        for (final e in c.emails) {
          for (final user in usersByKey[contactKey(e)] ?? const <ChatUser>[]) {
            known = true;
            if (names.containsKey(user.id)) continue;
            names[user.id] = c.name;
            matches.add(ContactMatch(user: user, contactName: c.name));
          }
        }
      }
      if (!known) others.add(c);
    }
    matches.sort((a, b) =>
        foldForSearch(a.contactName).compareTo(foldForSearch(b.contactName)));
    _names = names;
    _matches = matches;
    _others = others;
  }

  List<ContactMatch> searchMatches(String query) => query.trim().isEmpty
      ? _matches
      : [
          for (final m in _matches)
            if (matchesPerson(query,
                [m.contactName, m.user.username, m.user.displayName]))
              m,
        ];

  List<DeviceContact> searchOthers(String query) => query.trim().isEmpty
      ? _others
      : [
          for (final c in _others)
            if (matchesPerson(query, [c.name, ...c.emails])) c,
        ];
}

/// Lower case without the marks people leave out when they type: "sule" finds
/// "Şule", "jose" finds "José", and Turkish ı and i are one letter.
String foldForSearch(String s) {
  final out = StringBuffer();
  for (final rune in s.toLowerCase().runes) {
    // Combining marks, which is also what "İ" leaves behind in lower case.
    if (rune >= 0x300 && rune <= 0x36f) continue;
    final ch = String.fromCharCode(rune);
    out.write(_folds[ch] ?? ch);
  }
  return out.toString();
}

final Map<String, String> _folds = {
  for (final MapEntry(:key, :value) in const {
    'a': 'àáâãäåāăą',
    'c': 'çćčĉċ',
    'd': 'ďđ',
    'e': 'èéêëēĕėęě',
    'g': 'ğĝġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįı',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľł',
    'n': 'ñńņňŋ',
    'o': 'òóôõöøōŏő',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    't': 'ţťŧț',
    'u': 'ùúûüũūŭůűų',
    'w': 'ŵ',
    'y': 'ýÿŷ',
    'z': 'źżž',
    'ss': 'ß',
    'ae': 'æ',
    'oe': 'œ',
  }.entries)
    for (final ch in value.split('')) ch: key,
};

/// Whether every word of [query] appears in one of [fields], in any order:
/// "yil zey" finds "Zeynep Yılmaz". A leading @ is how people write handles.
bool matchesPerson(String query, List<String> fields) {
  final words = foldForSearch(query)
      .split(RegExp(r'\s+'))
      .map((w) => w.startsWith('@') ? w.substring(1) : w)
      .where((w) => w.isNotEmpty);
  final hay = [for (final f in fields) foldForSearch(f)];
  return words.every((w) => hay.any((h) => h.contains(w)));
}

/// Where [ContactSync] keeps an account's answer: its cache folder, which goes
/// when the account signs out. Holds no contact names.
class ContactSyncStore {
  const ContactSyncStore();

  Future<Map<String, dynamic>?> load(String userId) =>
      CacheStore.instance.loadContactSync(userId);

  /// Null deletes.
  Future<void> save(String userId, Map<String, dynamic>? state) =>
      CacheStore.instance.saveContactSync(userId, state);
}
