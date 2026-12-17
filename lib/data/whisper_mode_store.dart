import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which room is in whisper mode, and with whom, so the sticky mode
/// survives leaving the room and relaunching (docs/design/whispers.html 4.3).
///
/// Keyed by account and room: two people sharing a device never see each
/// other's mode. Failures are swallowed on purpose: a lost audience means the
/// composer opens in ordinary mode, which is the safe direction.
class WhisperModeStore {
  WhisperModeStore._();
  static final WhisperModeStore instance = WhisperModeStore._();

  static String keyFor(String userId, String roomId) =>
      'mh.whisperMode.$userId.$roomId';

  /// The saved audience for [roomId], or null when the room isn't in whisper
  /// mode.
  Future<List<String>?> load(String userId, String roomId) async {
    try {
      final p = await SharedPreferences.getInstance();
      return decode(p.getString(keyFor(userId, roomId)));
    } catch (e) {
      debugPrint('WhisperModeStore.load: $e');
      return null;
    }
  }

  /// Saves [audience], or forgets the room's mode when it's null or empty.
  Future<void> save(
      String userId, String roomId, List<String>? audience) async {
    try {
      final p = await SharedPreferences.getInstance();
      final key = keyFor(userId, roomId);
      if (audience == null || audience.isEmpty) {
        await p.remove(key);
      } else {
        await p.setString(key, jsonEncode(audience));
      }
    } catch (e) {
      debugPrint('WhisperModeStore.save: $e');
    }
  }

  @visibleForTesting
  static List<String>? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final v = jsonDecode(raw);
      if (v is! List) return null;
      final out = [for (final e in v) e.toString()];
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  /// True when nobody on [audience] is in [memberIds] any more: whisper mode
  /// has nothing left to address and ends. An empty [memberIds] means the
  /// roster hasn't loaded, which proves nothing, so it never ends the mode.
  static bool everyoneLeft(Iterable<String> audience, Set<String> memberIds) {
    if (memberIds.isEmpty) return false;
    return !audience.any(memberIds.contains);
  }
}
