@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/contacts/contact_sync.dart';
import 'package:monkeyhub/contacts/device_contacts.dart';
import 'package:monkeyhub/contacts/related_user.dart';
import 'package:monkeyhub/l10n/generated/app_localizations.dart';
import 'package:monkeyhub/models/chat_user.dart';
import 'package:monkeyhub/models/enums.dart';
import 'package:monkeyhub/screens/contacts_screen.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/theme/theme_scope.dart';

import 'contacts_fakes.dart';

void main() {
  late FakeDeviceContacts device;
  late FakeContactApi api;
  late FakeContactRepo repo;

  setUp(() {
    api = FakeContactApi()..add('zeynep@x.com', 'z', 'zey');
    repo = FakeContactRepo();
    device = FakeDeviceContacts()
      ..people = [
        const DeviceContact(id: '1', name: 'Zeynep Yılmaz', emails: ['zeynep@x.com']),
        for (var i = 0; i < 1500; i++) DeviceContact(id: 'p$i', name: 'Person $i'),
      ];
  });

  Future<ContactSync> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final sync = ContactSync(device: device, store: FakeContactStore());
    await tester.pumpWidget(ThemeScope(
      controller: ThemeController(BasicTheme.midnight()),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ContactsScreen(repo: repo, api: api, sync: sync),
      ),
    ));
    await tester.pumpAndSettle();
    return sync;
  }

  testWidgets('off, then on: matches under their contact name, the rest lazily',
      (tester) async {
    await open(tester);
    expect(find.text('Find people you know'), findsOneWidget);
    expect(api.asked, isEmpty);

    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(find.text('Zeynep Yılmaz'), findsOneWidget);
    expect(find.text('@zey'), findsOneWidget);
    expect(find.text('Send request'), findsOneWidget);
    expect(find.text('Person 0'), findsOneWidget);
    expect(find.text('Invite').evaluate().length, lessThan(40),
        reason: '1500 contacts must not be built at once');

    await tester.enterText(find.byType(EditableText), 'yil');
    await tester.pumpAndSettle();
    expect(find.text('Zeynep Yılmaz'), findsOneWidget);
    expect(find.text('Person 0'), findsNothing);
  });

  testWidgets('refused by the system, it says where to fix it', (tester) async {
    device.access = ContactsAccess.denied;
    await open(tester);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(find.text('Open Settings'), findsOneWidget);
    expect(api.sharing, isEmpty);
  });

  test('a match who is already a friend is the live friend', () {
    final friend = ChatUser(id: 'z', username: 'zey', name: 'Z');
    final match = ChatUser(id: 'z', username: 'zey', name: 'Z');
    expect(relatedUser(repo, match).friendshipStatus, FriendshipStatus.none);
    repo.friends = [friend];
    expect(relatedUser(repo, match), same(friend));
    expect(friend.friendshipStatus, FriendshipStatus.friend);
  });
}
