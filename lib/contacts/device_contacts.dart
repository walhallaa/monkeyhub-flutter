import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../ui/foundation/caps.dart';

/// One card in the device's address book: a name and its emails, nothing else.
class DeviceContact {
  const DeviceContact({
    required this.id,
    required this.name,
    this.emails = const [],
  });

  final String id;
  final String name;
  final List<String> emails;
}

/// [ask]: the system prompt can still be shown. [denied]: only Settings can
/// change it now.
enum ContactsAccess { granted, ask, denied }

/// The address book, through `monkeyhub/contacts` (`ContactsBridge` on iOS,
/// macOS and Android). Read only.
class DeviceContacts {
  const DeviceContacts();

  static const _channel = MethodChannel('monkeyhub/contacts');

  bool get supported => Caps.deviceContacts;

  Future<ContactsAccess> status() => _access('status');

  /// Shows the system prompt if it may still be shown.
  Future<ContactsAccess> request() => _access('request');

  Future<ContactsAccess> _access(String method) async {
    if (!supported) return ContactsAccess.denied;
    try {
      return switch (await _channel.invokeMethod<String>(method)) {
        'granted' => ContactsAccess.granted,
        'ask' => ContactsAccess.ask,
        _ => ContactsAccess.denied,
      };
    } catch (e) {
      debugPrint('[contacts] $method: $e');
      return ContactsAccess.denied;
    }
  }

  /// Every named card, in the device's own order. Null when it cannot be read.
  Future<List<DeviceContact>?> read() async {
    try {
      final rows = await _channel.invokeListMethod<Map>('read');
      if (rows == null) return null;
      return [
        for (final r in rows)
          DeviceContact(
            id: r['id'].toString(),
            name: r['name'].toString(),
            emails: [for (final e in (r['emails'] as List? ?? const [])) '$e'],
          ),
      ];
    } catch (e) {
      debugPrint('[contacts] read: $e');
      return null;
    }
  }

  Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<bool>('openSettings');
    } catch (e) {
      debugPrint('[contacts] openSettings: $e');
    }
  }
}
