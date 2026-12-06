import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/e2ee/e2ee.dart';

class _Store implements E2eeKeyStore {
  String? value;
  int writes = 0;
  int deletes = 0;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async {
    writes++;
    value = v;
  }

  @override
  Future<void> delete() async {
    deletes++;
    value = null;
  }
}

class _Boom implements Exception {}

void main() {
  group('E2eeKeyring', () {
    test('makes a 32-byte key once and reuses it', () async {
      final store = _Store();
      final ring = E2eeKeyring(store, random: Random(1));
      final a = await ring.loadOrCreate();
      final b = await ring.loadOrCreate();
      expect(a.length, 32);
      expect(b, a);
      expect(store.writes, 1);
      // Stored form is unpadded base64url of the same bytes.
      expect(store.value!.contains('='), isFalse);
      expect(base64Url.decode(base64Url.normalize(store.value!)), a);
    });

    test('replaces a stored value that is not 32 bytes', () async {
      for (final bad in ['', 'not base64!!', base64Url.encode([1, 2, 3])]) {
        final store = _Store()..value = bad;
        final key = await E2eeKeyring(store).loadOrCreate();
        expect(key.length, 32, reason: bad);
        expect(store.writes, 1, reason: bad);
      }
    });

    test('clear deletes the stored key', () async {
      final store = _Store();
      final ring = E2eeKeyring(store);
      await ring.loadOrCreate();
      await ring.clear();
      expect(store.value, isNull);
      expect(store.deletes, 1);
    });
  });

  group('E2ee', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('e2ee_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('unsupported platform: reports false and every call throws', () async {
      var touched = false;
      final e = E2ee.test(
        supported: false,
        keyStore: _Store(),
        directory: () async {
          touched = true;
          return dir;
        },
        opener: ({required path, required dbKey}) async {
          touched = true;
          throw _Boom();
        },
      );
      await expectLater(
        e.ensureDeviceKeys(),
        throwsA(isA<E2eeUnsupportedException>()),
      );
      await expectLater(
        e.listGroups(),
        throwsA(isA<E2eeUnsupportedException>()),
      );
      await e.wipe(); // a no-op, never throws
      expect(touched, isFalse);
    });

    test('importing the facade does not touch the platform', () {
      // The singleton's collaborators are built lazily; reading the flag is safe
      // on the test VM (not web, not a mobile target).
      expect(E2ee.isSupported, isA<bool>());
    });

    test('opens lazily with the stored key and a keystore path', () async {
      final store = _Store();
      final opens = <({String path, List<int> key})>[];
      var inits = 0;
      final e = E2ee.test(
        supported: true,
        keyStore: store,
        directory: () async => dir,
        init: () async => inits++,
        opener: ({required path, required dbKey}) async {
          opens.add((path: path, key: dbKey));
          throw _Boom();
        },
      );
      expect(opens, isEmpty);
      expect(store.value, isNull);
      await expectLater(e.deviceKeys(), throwsA(isA<_Boom>()));
      expect(opens.single.path, endsWith('keystore.sqlite'));
      expect(opens.single.path.startsWith(dir.path), isTrue);
      expect(opens.single.key.length, 32);
      expect(inits, 1);

      // A failed open is not cached: the retry opens again with the SAME key.
      await expectLater(e.deviceKeys(), throwsA(isA<_Boom>()));
      expect(opens, hasLength(2));
      expect(opens[1].key, opens[0].key);
      expect(store.writes, 1);
    });

    test('wipe removes keystore files and the key', () async {
      final store = _Store();
      final e = E2ee.test(
        supported: true,
        keyStore: store,
        directory: () async => dir,
        opener: ({required path, required dbKey}) async => throw _Boom(),
      );
      for (final s in ['', '-wal', '-shm']) {
        File('${dir.path}/keystore.sqlite$s').writeAsStringSync('x');
      }
      await expectLater(e.ensureOpen(), throwsA(isA<_Boom>()));
      expect(store.value, isNotNull);
      await e.wipe();
      expect(store.value, isNull);
      expect(dir.listSync(), isEmpty);
    });
  });
}
