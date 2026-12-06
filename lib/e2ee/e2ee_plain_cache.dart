import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../privacy/file_protection.dart';

/// Decrypted payloads, kept so a message is decrypted ONCE (docs/design/e2ee.html
/// 16). An MLS message key is deleted the moment it is used, so a second
/// decrypt of the same ciphertext fails: losing this cache loses the text.
///
/// Entries are keyed by message id plus the ciphertext fingerprint
/// ([E2eeWire.fingerprint]), so an edit (new ct on the same row) is a miss. A
/// message this device SENT is stored under its `clientId` first (the engine
/// cannot decrypt its own messages) and found by it once the row arrives.
abstract class E2eePlainCache {
  /// Reads a room's file into memory. Must complete before any decrypt of that
  /// room's rows, or a message already decrypted would be tried again and fail.
  Future<void> load(String roomId);

  /// Synchronous, memory only. Call [load] first.
  Map<String, dynamic>? get(String roomId, String id, String? clientId, String fp);

  void put(String roomId, String id, String fp, Map<String, dynamic> payload);
  void putByClient(
    String roomId,
    String clientId,
    String fp,
    Map<String, dynamic> payload,
  );

  Future<void> flush();

  /// Sign-out: forget everything in memory and on disk for this account.
  Future<void> clear();
}

/// In-memory only; tests, and the fallback where there is no disk (web never
/// reaches E2EE).
class MemoryPlainCache implements E2eePlainCache {
  final Map<String, Map<String, Map<String, dynamic>>> _rooms = {};

  @override
  Future<void> load(String roomId) async {}

  @override
  Map<String, dynamic>? get(
    String roomId,
    String id,
    String? clientId,
    String fp,
  ) {
    final hit = _rooms[roomId]?[id];
    if (hit != null && hit['fp'] == fp) {
      return (hit['p'] as Map).cast<String, dynamic>();
    }
    if (clientId != null) {
      final c = _rooms[roomId]?['c:$clientId'];
      if (c != null && c['fp'] == fp) {
        final p = (c['p'] as Map).cast<String, dynamic>();
        put(roomId, id, fp, p);
        return p;
      }
    }
    return null;
  }

  @override
  void put(String roomId, String id, String fp, Map<String, dynamic> payload) {
    (_rooms[roomId] ??= {})[id] = {'fp': fp, 'p': payload};
    _changed(roomId);
  }

  @override
  void putByClient(
    String roomId,
    String clientId,
    String fp,
    Map<String, dynamic> payload,
  ) {
    // Same map, `c:` prefix: persisted with the room, so a restart between
    // send and echo still finds it.
    (_rooms[roomId] ??= {})['c:$clientId'] = {'fp': fp, 'p': payload};
    _changed(roomId);
  }

  @protected
  void _changed(String roomId) {}

  @override
  Future<void> flush() async {}

  @override
  Future<void> clear() async {
    _rooms.clear();
  }
}

/// The on-disk cache: one JSON file per room under the account's cache folder
/// (`<app-documents>/cache/<userId>/e2ee_plain_<roomId>.json`), the same folder
/// `CacheStore` uses, so it is covered by the same `FileProtection.protect`
/// (complete file protection, excluded from backup) and by the same wipe on
/// sign-out. It is never written anywhere else.
class FilePlainCache extends MemoryPlainCache {
  FilePlainCache(this.userId, {Future<Directory> Function()? baseDir})
      : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final String userId;
  final Future<Directory> Function() _baseDir;
  final Set<String> _loaded = {};
  final Map<String, Future<void>> _loading = {};
  final Set<String> _dirty = {};
  Timer? _timer;
  Future<void> _writes = Future.value();

  Future<File> _file(String roomId) async {
    final docs = await _baseDir();
    final dir = Directory('${docs.path}/cache/$userId');
    if (!await dir.exists()) await dir.create(recursive: true);
    FileProtection.protect(dir.path);
    return File('${dir.path}/e2ee_plain_$roomId.json');
  }

  @override
  Future<void> load(String roomId) {
    if (_loaded.contains(roomId)) return Future.value();
    return _loading[roomId] ??= () async {
      try {
        final f = await _file(roomId);
        if (await f.exists()) {
          final j = jsonDecode(await f.readAsString());
          if (j is Map) {
            final rows = (_rooms[roomId] ??= {});
            for (final e in j.entries) {
              final v = e.value;
              if (v is Map && v['fp'] is String && v['p'] is Map) {
                // Whatever this run already wrote wins over the file.
                rows.putIfAbsent(e.key as String, () => v.cast<String, dynamic>());
              }
            }
          }
        }
      } catch (e) {
        debugPrint('e2ee plain cache load failed: $e');
      } finally {
        _loaded.add(roomId);
        _loading.remove(roomId);
      }
    }();
  }

  @override
  void _changed(String roomId) {
    _dirty.add(roomId);
    _timer ??= Timer(const Duration(milliseconds: 600), () {
      _timer = null;
      unawaited(flush());
    });
  }

  @override
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    final rooms = _dirty.toList();
    _dirty.clear();
    _writes = _writes.then((_) async {
      for (final roomId in rooms) {
        try {
          final f = await _file(roomId);
          final all = <String, dynamic>{
            ...?_rooms[roomId],
          };
          await f.writeAsString(jsonEncode(all));
        } catch (e) {
          debugPrint('e2ee plain cache save failed: $e');
        }
      }
    });
    return _writes;
  }

  @override
  Future<void> clear() async {
    _timer?.cancel();
    _timer = null;
    _dirty.clear();
    await _writes;
    final docs = await _baseDir();
    final dir = Directory('${docs.path}/cache/$userId');
    try {
      if (await dir.exists()) {
        await for (final e in dir.list()) {
          if (e is File && e.path.contains('e2ee_plain_')) await e.delete();
        }
      }
    } catch (_) {}
    await super.clear();
    _loaded.clear();
  }
}
