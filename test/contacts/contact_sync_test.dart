@TestOn('vm')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/contacts/contact_key.dart';
import 'package:monkeyhub/contacts/contact_sync.dart';
import 'package:monkeyhub/contacts/device_contacts.dart';

import 'contacts_fakes.dart';

/// Contact sync asks the server as little as it can and tells it no names, and
/// everything on screen is searched in memory.
void main() {
  late FakeDeviceContacts device;
  late FakeContactStore store;
  late FakeContactApi api;
  late DateTime now;
  ContactSync make() =>
      ContactSync(device: device, store: store, now: () => now);

  setUp(() {
    now = DateTime(2026, 12, 25, 12);
    store = FakeContactStore();
    api = FakeContactApi()..add('zeynep@gmail.com', 'z', 'zey');
    device = FakeDeviceContacts()
      ..people = const [
        DeviceContact(id: '1', name: 'Şule Çelik', emails: ['sule@x.com']),
        DeviceContact(id: '2', name: 'Zeynep Yılmaz', emails: ['Zey.Nep@gmail.com']),
        DeviceContact(id: '3', name: 'Ali'),
      ];
  });

  Future<ContactSync> turnedOn() async {
    final sync = make();
    await sync.open('me', api);
    expect(await sync.turnOn(api), ContactSyncResult.on);
    return sync;
  }

  test('the key matches the server, byte for byte', () {
    // The same vectors as backend/convex/contacts.test.ts.
    expect(contactKey('ada.lovelace+work@googlemail.com'),
        '5ab4a99181d3dbf1dadba689c9a680c47b11a6c48d1d5676b17f819e571c4159');
    expect(contactKey(' Ada@Example.com '),
        'eaf776011529b07d8098963a72e463ed48b7732011018c0b5a2719a20d5a9324');
    for (final bad in ['', '@x.com', 'a@', 'nope', 'a b@x.com', '+tag@gmail.com']) {
      expect(contactKey(bad), isNull, reason: bad);
    }
  });

  test('off, it neither reads the address book nor asks the server', () async {
    final sync = make();
    await sync.open('me', api);
    expect(sync.on, isFalse);
    expect(sync.others, isEmpty);
    expect(api.asked, isEmpty);
  });

  test('a match shows under its contact name; the rest can be invited', () async {
    final sync = await turnedOn();
    expect(sync.matches.single.contactName, 'Zeynep Yılmaz');
    expect(sync.matches.single.user.username, 'zey');
    expect(sync.nameFor('z'), 'Zeynep Yılmaz');
    expect([for (final c in sync.others) c.name], ['Şule Çelik', 'Ali']);
    // Hashes only.
    expect(api.asked.single, everyElement(matches(RegExp(r'^[0-9a-f]{64}$'))));
    expect(store.disk['me'].toString(), isNot(contains('Yılmaz')));
  });

  test('a later launch answers from disk until something changed', () async {
    await turnedOn();
    api.asked.clear();

    final next = make();
    await next.open('me', api);
    expect(next.nameFor('z'), 'Zeynep Yılmaz');
    expect(api.asked, isEmpty, reason: 'same emails, same day');

    device.people = [
      ...device.people,
      const DeviceContact(id: '4', name: 'New', emails: ['new@x.com']),
    ];
    await make().open('me', api);
    expect(api.asked, hasLength(1), reason: 'an email was added');

    now = now.add(const Duration(days: 1));
    await make().open('me', api);
    expect(api.asked, hasLength(2), reason: 'a day old');
  });

  test('opening many screens is one refresh', () async {
    final sync = await turnedOn();
    api.asked.clear();
    now = now.add(const Duration(days: 2));
    await Future.wait([for (var i = 0; i < 5; i++) sync.open('me', api)]);
    await sync.open('me', api);
    expect(api.asked, hasLength(1));
  });

  test('a big address book is asked in pages, up to the cap', () async {
    device.people = [
      for (var i = 0; i < 2300; i++)
        DeviceContact(id: '$i', name: 'P$i', emails: ['p$i@x.com']),
    ];
    await turnedOn();
    expect([for (final a in api.asked) a.length], [500, 500, 500, 500]);
  });

  test('turned off on another device, this one follows', () async {
    await turnedOn();
    api.sharedElsewhere = false;
    now = now.add(const Duration(days: 1));
    final sync = make();
    await sync.open('me', api);
    expect(sync.on, isFalse);
    expect(sync.matches, isEmpty);
    expect(store.disk['me'], isNull);
  });

  test('turning off tells the server, and stays on if it cannot', () async {
    final sync = await turnedOn();
    api.offline = true;
    expect(await sync.turnOff(api), isFalse);
    expect(sync.on, isTrue);
    api.offline = false;
    expect(await sync.turnOff(api), isTrue);
    expect(sync.on, isFalse);
    expect(sync.nameFor('z'), isNull);
    expect(api.sharing, [true, false]);
  });

  test('refused by the system, the server is never told', () async {
    device.access = ContactsAccess.denied;
    final sync = make();
    await sync.open('me', api);
    expect(await sync.turnOn(api), ContactSyncResult.denied);
    expect(api.sharing, isEmpty);
    expect(sync.on, isFalse);
  });

  test('another account on this phone starts from nothing', () async {
    final sync = await turnedOn();
    await sync.open('other', api);
    expect(sync.on, isFalse);
    expect(sync.matches, isEmpty);
  });

  test('search takes words in any order, without accents, and handles', () async {
    final sync = await turnedOn();
    for (final q in ['zey', 'yilmaz zeynep', 'YIL', '@zey', ' zeynep ']) {
      expect(sync.searchMatches(q), hasLength(1), reason: q);
    }
    expect(sync.searchMatches('ali'), isEmpty);
    expect(sync.searchOthers('sule celik').single.name, 'Şule Çelik');
    expect(sync.searchOthers('sule@x').single.name, 'Şule Çelik');
    expect(sync.searchOthers('İ'), isNotEmpty);
  });
}
