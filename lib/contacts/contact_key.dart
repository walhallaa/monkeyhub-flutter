import 'dart:convert';

import 'package:crypto/crypto.dart';

/// One spelling per mailbox, or null when [raw] is not an email.
///
/// MUST match `normalizeEmail` in `backend/convex/contactKeysCore.ts`: the two
/// sides meet only as hashes, so a difference is a silent miss. Both tests pin
/// the same vectors.
String? normalizeContactEmail(String raw) {
  final email = raw.trim().toLowerCase();
  final at = email.lastIndexOf('@');
  if (at <= 0 || at == email.length - 1 || email.contains(RegExp(r'\s'))) {
    return null;
  }
  var local = email.substring(0, at);
  var domain = email.substring(at + 1);
  if (domain == 'googlemail.com') domain = 'gmail.com';
  if (domain == 'gmail.com') {
    local = local.split('+').first.replaceAll('.', '');
  }
  return local.isEmpty ? null : '$local@$domain';
}

/// What the server is asked about instead of the address itself.
String? contactKey(String email) {
  final normalized = normalizeContactEmail(email);
  if (normalized == null) return null;
  return sha256.convert(utf8.encode('mh-contact:$normalized')).toString();
}
