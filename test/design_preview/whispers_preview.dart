// Whispers: the composer lane + field + send disc, the picker, and received /
// own whisper bubbles in both looks, in the glass and Material kits.
//
//   flutter test test/design_preview/whispers_preview.dart
//
// Writes build/design_preview/whisper_<kit>_<theme>[_picker].png
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/chat_api.dart';
import 'package:monkeyhub/data/settings_store.dart';
import 'package:monkeyhub/models/chat_message.dart';
import 'package:monkeyhub/models/chat_user.dart';
import 'package:monkeyhub/models/whisper.dart';
import 'package:monkeyhub/screens/whisper_style_screen.dart';
import 'package:monkeyhub/theme/theme_scope.dart';
import 'package:monkeyhub/ui/foundation/ui_kit.dart';
import 'package:monkeyhub/widgets/chat_composer.dart';
import 'package:monkeyhub/widgets/composer_whisper_card.dart';
import 'package:monkeyhub/widgets/message_bubble.dart';
import 'package:monkeyhub/widgets/whisper_glyph.dart';
import 'package:monkeyhub/widgets/whisper_picker_sheet.dart';

import 'preview_kit.dart';

class _Api extends Fake implements ChatApi {}

final _users = {
  for (final (id, n) in [
    ('a', 'Ayşe Demir'),
    ('c', 'Can Yilmaz'),
    ('d', 'Deniz Kaya'),
    ('e', 'Ece Arslan'),
    ('al', 'Ali Veli'),
  ])
    id: ChatUser(id: id, username: n.split(' ').first.toLowerCase(), name: n),
};

ChatMessage _msg(String id, String from, String text, List<String> to) =>
    ChatMessage(
      id: id,
      roomId: 'r',
      senderId: from,
      senderName: _users[from]?.name ?? 'Me',
      content: text,
      createdAt: DateTime(2026, 12, 17, 21, 4),
      whisperTo: to,
    );

class _Board extends StatelessWidget {
  const _Board();

  @override
  Widget build(BuildContext context) {
    final api = _Api();
    final people = [_users['a']!, _users['c']!, _users['d']!];
    final c1 = TextEditingController(text: 'Don\'t tell Ali yet');
    final c2 = TextEditingController(text: 'Meet at 8?');
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(0, 56, 0, 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: MessageBubble(
                    message: _msg('1', 'a', 'Did you see what Ali wrote?',
                        ['me', 'c']),
                    now: DateTime(2026, 12, 17, 21, 5),
                    currentUserId: 'me',
                    api: api,
                    author: _users['a'],
                    senderName: 'Ayşe',
                  ),
                ),
                MessageBubble(
                  message: _msg('2', 'me', 'Yes. We should talk later.',
                      ['a', 'c']),
                  now: DateTime(2026, 12, 17, 21, 5),
                  currentUserId: 'me',
                  api: api,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ComposerWhisperCard(
            people: people,
            api: api,
            showFirstUse: true,
            onClose: () {},
            onOpenPicker: () {},
            onFirstUseDismissed: () {},
          ),
          ChatComposerClassic(
            controller: c1,
            ephemeral: false,
            onSend: () {},
            whisper: true,
            hint: 'Whisper to Ayşe, Can and Deniz',
          ),
          const SizedBox(height: 8),
          ChatComposerLiquid(
            controller: c2,
            ephemeral: false,
            onSend: () {},
            whisper: true,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          ),
          const SizedBox(height: 14),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: WhisperPreviewBubble(style: WhisperBubbleStyle.edgeOnly),
          ),
        ],
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    await loadPreviewFonts();
  });

  for (final kit in [UiKit.liquid, UiKit.material]) {
    for (final id in ['basic', 'basic_daylight']) {
      for (final style in WhisperBubbleStyle.values) {
        testWidgets('whispers ${kit.name} $id ${style.name}', (tester) async {
          final theme = ThemeController.byId(id);
          // The in-memory value flips before the storage write, which has no
          // platform channel under flutter_test: not awaited.
          unawaited(
              SettingsStore.instance.setWhisperBubbleStyle(style).catchError((_) {}));
          await snap(
            tester,
            previewApp(theme, UiKitScope(kit: kit, child: const _Board())),
            'whisper_${kit.name}_${id}_${style.name}.png',
            settle: const Duration(milliseconds: 900),
          );
        });
      }
      testWidgets('whisper picker ${kit.name} $id', (tester) async {
        final theme = ThemeController.byId(id);
        await snap(
          tester,
          previewApp(
            theme,
            UiKitScope(
              kit: kit,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: 700,
                  child: WhisperPickerSheet(
                    api: _Api(),
                    roomId: 'r',
                    members: _users,
                    initial: const ['a', 'c'],
                    candidatesLoader: () async => const WhisperCandidates(
                      allowed: true,
                      max: 32,
                      people: [
                        WhisperCandidate(userId: 'a', ready: true),
                        WhisperCandidate(userId: 'c', ready: true),
                        WhisperCandidate(userId: 'd', ready: false),
                        WhisperCandidate(userId: 'e', ready: true),
                        WhisperCandidate(userId: 'al', ready: true),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          'whisper_picker_${kit.name}_$id.png',
          settle: const Duration(milliseconds: 1200),
          act: () async {},
        );
      });
    }
  }

  testWidgets('whisper glyphs', (tester) async {
    final theme = ThemeController.byId('basic');
    Widget row(double s) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final g in WhisperGlyph.values)
              WhisperGlyphIcon(color: Colors.white, size: s, look: g),
          ],
        );
    await snap(
      tester,
      previewApp(
        theme,
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [row(120), const SizedBox(height: 40), row(28), const SizedBox(height: 24), row(14)],
        ),
      ),
      'whisper_glyphs.png',
    );
  });
}
