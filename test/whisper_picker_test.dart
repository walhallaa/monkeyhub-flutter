import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/chat_api.dart';
import 'package:monkeyhub/models/chat_user.dart';
import 'package:monkeyhub/models/whisper.dart';
import 'package:monkeyhub/theme/theme_scope.dart';
import 'package:monkeyhub/widgets/whisper_picker_sheet.dart';

import 'design_preview/preview_kit.dart';

class _Api extends Fake implements ChatApi {}

final _users = {
  for (final (id, n) in [('z', 'Zeynep'), ('g', 'Goksu'), ('u', 'Uygar')])
    id: ChatUser(id: id, username: n.toLowerCase(), name: n),
};

Widget _sheet(List<WhisperCandidate> people, List<String> initial) =>
    previewApp(
      ThemeController.byId('basic'),
      SizedBox(
        height: 700,
        child: WhisperPickerSheet(
          api: _Api(),
          roomId: 'r',
          members: _users,
          initial: initial,
          candidatesLoader: () async =>
              WhisperCandidates(allowed: true, max: 32, people: people),
        ),
      ),
    );

void main() {
  testWidgets(
      'ticking the only ready person is a whisper, not "everyone", while '
      'others are on old builds', (tester) async {
    await tester.pumpWidget(_sheet(const [
      WhisperCandidate(userId: 'z', ready: true),
      WhisperCandidate(userId: 'g', ready: false),
      WhisperCandidate(userId: 'u', ready: false),
    ], const ['z']));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Send to everyone'), findsNothing);
    expect(find.text('Whisper to 1'), findsOneWidget);
    expect(find.textContaining("won't"), findsOneWidget);
  });

  testWidgets('ticking every person in the room offers a normal send',
      (tester) async {
    await tester.pumpWidget(_sheet(const [
      WhisperCandidate(userId: 'z', ready: true),
      WhisperCandidate(userId: 'g', ready: true),
      WhisperCandidate(userId: 'u', ready: true),
    ], const ['z', 'g', 'u']));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Send to everyone'), findsOneWidget);
  });
}
