import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/models/chat_message.dart';
import 'package:monkeyhub/models/whisper_audience.dart';

ChatMessage _m(String from, List<String>? to) => ChatMessage(
      id: 'm',
      roomId: 'r',
      senderId: from,
      senderName: from,
      content: 'x',
      createdAt: DateTime(2026),
      whisperTo: to,
    );

void main() {
  test('a reply to a public message carries no audience', () {
    expect(parentWhisperAudience(_m('a', null), 'me'), isNull);
  });

  test('a reply to a whisper goes to its list plus its sender, minus me', () {
    expect(
      parentWhisperAudience(_m('a', ['me', 'c']), 'me')!.toSet(),
      {'a', 'c'},
    );
    expect(
      parentWhisperAudience(_m('me', ['a', 'c']), 'me')!.toSet(),
      {'a', 'c'},
    );
  });

  test('narrowing never widens', () {
    expect(narrowWhisperAudience(['a', 'z'], ['a', 'c']), ['a']);
    expect(narrowWhisperAudience(['z'], ['a', 'c']), ['a', 'c']);
    expect(narrowWhisperAudience(null, ['a', 'c']), ['a', 'c']);
  });
}
