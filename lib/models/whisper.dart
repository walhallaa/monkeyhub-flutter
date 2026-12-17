/// Wire-side models for whispers (docs/design/whispers.html 6.5): the picker's
/// candidate list and the parsed `WHISPER_*` refusals.
library;

import 'chat_user.dart';

/// Typists who are WHISPERING (to this viewer). The typing streams hand the
/// UI plain [ChatUser]s; the repository marks the ones the server flagged
/// (`whisper: true`, or a room in `whisperRooms`) here, and the typing label
/// reads the mark, so no typing widget's signature had to change.
final Expando<bool> _whisperTypists = Expando<bool>('whisperTypists');

/// Marks [u] as a whisperer. Repository use only.
ChatUser markWhisperTypist(ChatUser u) {
  _whisperTypists[u] = true;
  return u;
}

bool isWhisperTypist(ChatUser u) => _whisperTypists[u] == true;

/// One person the viewer could whisper to.
class WhisperCandidate {
  const WhisperCandidate({required this.userId, required this.ready});

  final String userId;

  /// Every live device of theirs understands whispers. A person who isn't
  /// ready is shown disabled ("needs the latest app"), never silently dropped.
  final bool ready;
}

/// `whispers:candidates({roomId})`.
class WhisperCandidates {
  const WhisperCandidates({
    required this.allowed,
    required this.max,
    required this.people,
    this.capped = false,
  });

  /// The roster had more than 200 people and only the first 200 are listed.
  final bool capped;

  /// Nobody to whisper to, whispers off: what a malformed or old-server reply
  /// reads as.
  static const none = WhisperCandidates(allowed: false, max: 32, people: []);

  final bool allowed;

  /// Most people one whisper may name (the server says 32).
  final int max;
  final List<WhisperCandidate> people;

  factory WhisperCandidates.fromJson(Object? j) {
    if (j is! Map) return none;
    final people = <WhisperCandidate>[];
    final raw = j['people'];
    if (raw is List) {
      for (final p in raw) {
        if (p is! Map) continue;
        final id = p['userId']?.toString();
        if (id == null || id.isEmpty) continue;
        people.add(WhisperCandidate(userId: id, ready: p['ready'] == true));
      }
    }
    return WhisperCandidates(
      allowed: j['allowed'] == true,
      max: j['max'] is num ? (j['max'] as num).toInt() : 32,
      capped: j['capped'] == true,
      people: List.unmodifiable(people),
    );
  }

  Set<String> get readyIds => {
        for (final p in people)
          if (p.ready) p.userId,
      };
}

/// Every refusal the server gives a whisper send.
enum WhisperFailureCode {
  notAllowed('WHISPER_NOT_ALLOWED'),
  tooMany('WHISPER_TOO_MANY'),
  notMember('WHISPER_NOT_MEMBER'),
  blocked('WHISPER_BLOCKED'),
  notReady('WHISPER_NOT_READY'),
  replyPublic('WHISPER_REPLY_PUBLIC'),
  replyWidens('WHISPER_REPLY_WIDENS'),
  noEveryone('WHISPER_NO_EVERYONE'),
  noPin('WHISPER_NO_PIN'),
  noForward('WHISPER_NO_FORWARD'),
  e2ee('WHISPER_E2EE');

  const WhisperFailureCode(this.wire);
  final String wire;
}

/// A parsed `WHISPER_*` refusal: the code, and the user ids after the `:`
/// (the people who made the send impossible), which drive the inline fixes
/// "Send to Ayşe only" / "Send without Can".
class WhisperFailure {
  const WhisperFailure(this.code, [this.userIds = const []]);

  final WhisperFailureCode code;
  final List<String> userIds;

  /// The fix is dropping [userIds] from the audience and sending again.
  bool get canSendWithoutThem =>
      userIds.isNotEmpty &&
      (code == WhisperFailureCode.notMember ||
          code == WhisperFailureCode.blocked ||
          code == WhisperFailureCode.notReady);

  /// Whispers are off or impossible here: nothing a re-send can fix.
  bool get endsWhisperMode =>
      code == WhisperFailureCode.notAllowed ||
      code == WhisperFailureCode.e2ee;

  /// The audience left once [userIds] are removed from [audience].
  List<String> reduce(List<String> audience) {
    final drop = userIds.toSet();
    return [
      for (final id in audience)
        if (!drop.contains(id)) id,
    ];
  }

  /// `CODE` or `CODE:id,id`, the shape the server throws.
  String get wire =>
      userIds.isEmpty ? code.wire : '${code.wire}:${userIds.join(',')}';

  static final _re = RegExp(r'WHISPER_[A-Z0-9_]+(?::([A-Za-z0-9_,]+))?');

  /// Reads a refusal out of an error's text (Convex wraps the thrown message
  /// in its own prefix and sometimes a trailing stack), or null when [error]
  /// isn't a whisper refusal.
  static WhisperFailure? parse(Object error) => parseText(error.toString());

  static WhisperFailure? parseText(String text) {
    for (final m in _re.allMatches(text)) {
      final whole = m.group(0)!;
      final name = m.group(1) == null
          ? whole
          : whole.substring(0, whole.length - m.group(1)!.length - 1);
      for (final c in WhisperFailureCode.values) {
        if (c.wire != name) continue;
        final ids = m.group(1);
        return WhisperFailure(c, [
          if (ids != null)
            for (final id in ids.split(','))
              if (id.isNotEmpty) id,
        ]);
      }
    }
    return null;
  }
}
