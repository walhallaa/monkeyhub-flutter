// The Contacts page (docs/design/contact-sync.md): off, on, and on but not
// findable, dark and light, plus Turkish for the longest copy.
//
//   flutter test test/design_preview/contacts_preview.dart
//
// PNGs: build/design_preview/contacts_<shot>_<theme>.png
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/contacts/contact_sync.dart';
import 'package:monkeyhub/contacts/device_contacts.dart';
import 'package:monkeyhub/screens/contacts_screen.dart';
import 'package:monkeyhub/theme/theme_scope.dart';

import '../contacts/contacts_fakes.dart';
import 'preview_kit.dart';

void main() {
  setUpAll(loadPreviewFonts);
  for (final id in ['basic', 'basic_daylight']) {
    for (final (shot, on, findable, lang) in [
      ('off', false, true, 'en'),
      ('off_tr', false, true, 'tr'),
      ('on', true, true, 'en'),
      ('hidden', true, false, 'en'),
    ]) {
      testWidgets('$shot $id', (tester) async {
        final api = FakeContactApi()
          ..findable = findable
          ..add('z@x.com', 'z', 'zey')
          ..add('b@x.com', 'b', 'burak');
        final device = FakeDeviceContacts()
          ..people = [
            const DeviceContact(id: '1', name: 'Zeynep Yılmaz', emails: ['z@x.com']),
            const DeviceContact(id: '2', name: 'Burak from climbing', emails: ['b@x.com']),
            for (final n in ['Ada Lovelace', 'Ali', 'Şule Çelik', 'Tom', 'Uma', 'Victor'])
              DeviceContact(id: n, name: n, emails: n == 'Ali' ? [] : ['${n[0].toLowerCase()}@mail.com']),
          ];
        final sync = ContactSync(device: device, store: FakeContactStore());
        await sync.open('me', api);
        if (on) await sync.turnOn(api);
        await snap(
          tester,
          previewApp(
            ThemeController.byId(id),
            ContactsScreen(repo: FakeContactRepo(), api: api, sync: sync),
            locale: Locale(lang),
          ),
          'contacts_${shot}_$id.png',
          dpr: 2,
        );
      });
    }
  }
}
