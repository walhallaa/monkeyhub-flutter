import 'chat_message.dart';

/// The audience a reply to [parent] must carry: the whisper's list plus its
/// sender, minus [me]. Null when [parent] is not a whisper (a reply to a public
/// message needs no audience of its own).
///
/// A reply to a whisper is a whisper to the same people, or the server refuses
/// it (`WHISPER_REPLY_PUBLIC`).
List<String>? parentWhisperAudience(ChatMessage parent, String? me) {
  if (!parent.isWhisper) return null;
  final out = <String>{...parent.whisperTo!, parent.senderId}..remove(me);
  return out.isEmpty ? null : out.toList();
}

/// Replying to a whisper while already in whisper mode with [current]: the
/// parent's list narrowed to the people on [current] who are also on it, never
/// widened. When none of [current] is on the parent's list, the parent's list
/// is used (docs/design/whispers.html section 5).
List<String> narrowWhisperAudience(List<String>? current, List<String> theirs) {
  if (current == null || current.isEmpty) return theirs;
  final both = [
    for (final id in current)
      if (theirs.contains(id)) id,
  ];
  return both.isEmpty ? theirs : both;
}
