import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/data/whisper_mode_store.dart';
import 'package:monkeyhub/models/chat_message.dart';
import 'package:monkeyhub/models/chat_room.dart';
import 'package:monkeyhub/models/whisper.dart';

Map<String, dynamic> _msg({Object? whisperTo}) => {
      '_id': 'm1',
      'roomId': 'r1',
      'userId': 'u1',
      'senderName': 'Ece',
      'content': 'psst',
      'createdAt': 1700000000000,
      'type': 'text',
      if (whisperTo != null) 'whisperTo': whisperTo,
    };

Map<String, dynamic> _room(Map<String, dynamic> extra) => {
      '_id': 'r1',
      'name': 'Crew',
      'createdBy': 'u1',
      'createdAt': 1700000000000,
      'isPrivate': true,
      'memberCount': 4,
      ...extra,
    };

void main() {
  group('ChatMessage whisperTo', () {
    test('absent or empty is an ordinary message', () {
      expect(ChatMessage.fromJson(_msg()).isWhisper, isFalse);
      expect(ChatMessage.fromJson(_msg(whisperTo: [])).isWhisper, isFalse);
      expect(ChatMessage.fromJson(_msg(whisperTo: [])).whisperTo, isNull);
    });

    test('round-trips through toJson (the cache and the outbox)', () {
      final m = ChatMessage.fromJson(_msg(whisperTo: ['a', 'b']));
      expect(m.isWhisper, isTrue);
      expect(m.whisperTo, ['a', 'b']);
      final back = ChatMessage.fromJson(m.toJson());
      expect(back.whisperTo, ['a', 'b']);
      expect(ChatMessage.fromJson(_msg()).toJson().containsKey('whisperTo'),
          isFalse);
    });

    test('copyWith carries it, and can narrow it', () {
      final m = ChatMessage.fromJson(_msg(whisperTo: ['a', 'b']));
      expect(m.copyWith(content: 'x').whisperTo, ['a', 'b']);
      expect(m.copyWith(whisperTo: ['a']).whisperTo, ['a']);
    });
  });

  group('ChatRoom whisper fields', () {
    test('default off, parsed, and cached', () {
      final plain = ChatRoom.fromJson(_room({}));
      expect(plain.lastMessageWhisper, isFalse);
      expect(plain.whispersAllowed, isFalse);
      final r = ChatRoom.fromJson(
          _room({'lastMessageWhisper': true, 'whispersAllowed': true}));
      expect(r.lastMessageWhisper, isTrue);
      expect(r.whispersAllowed, isTrue);
      final back = ChatRoom.fromJson(r.toJson());
      expect(back.lastMessageWhisper, isTrue);
      expect(back.whispersAllowed, isTrue);
    });
  });

  group('WhisperFailure', () {
    test('splits the code from the ids after the colon', () {
      final f = WhisperFailure.parse(
          Exception('Uncaught Error: WHISPER_BLOCKED:abc123,def456 at x'))!;
      expect(f.code, WhisperFailureCode.blocked);
      expect(f.userIds, ['abc123', 'def456']);
      expect(f.canSendWithoutThem, isTrue);
      expect(f.reduce(['abc123', 'zzz']), ['zzz']);
      expect(f.wire, 'WHISPER_BLOCKED:abc123,def456');
    });

    test('codes without ids', () {
      final f = WhisperFailure.parseText('WHISPER_NOT_ALLOWED')!;
      expect(f.code, WhisperFailureCode.notAllowed);
      expect(f.userIds, isEmpty);
      expect(f.canSendWithoutThem, isFalse);
      expect(f.endsWhisperMode, isTrue);
    });

    test('every contract code parses, and others do not', () {
      for (final c in WhisperFailureCode.values) {
        expect(WhisperFailure.parseText('Error: ${c.wire}')!.code, c);
      }
      expect(WhisperFailure.parseText('RATE_LIMITED'), isNull);
      expect(WhisperFailure.parseText('WHISPER_SOMETHING_NEW'), isNull);
    });
  });

  group('WhisperCandidates', () {
    test('parses the one-shot reply', () {
      final c = WhisperCandidates.fromJson({
        'allowed': true,
        'max': 32,
        'people': [
          {'userId': 'a', 'ready': true},
          {'userId': 'b', 'ready': false},
        ],
      });
      expect(c.allowed, isTrue);
      expect(c.max, 32);
      expect(c.readyIds, {'a'});
    });

    test('a bad reply reads as nobody and not allowed', () {
      expect(WhisperCandidates.fromJson(null).allowed, isFalse);
      expect(WhisperCandidates.fromJson('x').people, isEmpty);
    });
  });

  group('WhisperModeStore', () {
    test('decodes what it saves and rejects junk', () {
      expect(WhisperModeStore.decode('["a","b"]'), ['a', 'b']);
      expect(WhisperModeStore.decode('[]'), isNull);
      expect(WhisperModeStore.decode('nope'), isNull);
      expect(WhisperModeStore.decode(null), isNull);
    });

    test('mode ends only when a loaded roster has none of the list', () {
      expect(WhisperModeStore.everyoneLeft(['a'], {}), isFalse);
      expect(WhisperModeStore.everyoneLeft(['a', 'b'], {'b', 'c'}), isFalse);
      expect(WhisperModeStore.everyoneLeft(['a', 'b'], {'c'}), isTrue);
    });
  });
}
