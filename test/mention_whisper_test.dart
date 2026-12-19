import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/data/mention_session.dart';
import 'package:monkeyhub/l10n/generated/app_localizations.dart';
import 'package:monkeyhub/models/chat_user.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/theme/theme_scope.dart';
import 'package:monkeyhub/widgets/mention_picker.dart';
import 'package:monkeyhub/widgets/mention_text_controller.dart';

/// "Whisper" on a person in the `@` list (docs/design/whispers.html 4.1).
void main() {
  final roster = [
    ChatUser(id: 'z', username: 'zeynep', name: 'Zeynep Oz'),
    ChatUser(id: 'g', username: 'goksu', name: 'Goksu Kaya'),
    ChatUser(id: 'u', username: 'uygar', name: 'Uygar Demir'),
  ];

  MentionSession session(MentionTextController c) => MentionSession(
        controller: c,
        roster: () => roster,
        selfUserId: 'me',
        allowEveryone: () => true,
      );

  void typeInto(MentionTextController c, String text) =>
      c.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );

  test('taking a row for a whisper removes the @query, not the sentence', () {
    final c = MentionTextController();
    final s = session(c);
    typeInto(c, 'hey @zey');
    expect(s.isOpen, isTrue);
    final row = [for (var i = 0; i < s.itemCount; i++) s.userAt(i)?.id]
        .indexOf('z');
    expect(s.takeForWhisper(row)?.id, 'z');
    expect(c.text, 'hey ');
    expect(c.selection.baseOffset, 4);
    expect(s.isOpen, isFalse);
    expect(c.handles, isEmpty, reason: 'no mention is committed');
  });

  test('mid-sentence it leaves one space, not two', () {
    final c = MentionTextController();
    final s = session(c);
    c.value = const TextEditingValue(
      text: 'hey @zey come',
      selection: TextSelection.collapsed(offset: 8),
    );
    final row = [for (var i = 0; i < s.itemCount; i++) s.userAt(i)?.id]
        .indexOf('z');
    s.takeForWhisper(row);
    expect(c.text, 'hey come');
  });

  test('@everyone has no person to whisper', () {
    final c = MentionTextController();
    final s = session(c);
    typeInto(c, '@');
    expect(s.showEveryone, isTrue);
    expect(s.userAt(0), isNull);
    expect(s.takeForWhisper(0), isNull);
    expect(c.text, '@');
  });

  Widget host(MentionSession s, MentionWhisper? w) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ThemeScope(
          controller: ThemeController(BasicTheme.midnight()),
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 390,
                child: RepaintBoundary(
                  key: const ValueKey('shot'),
                  child: MentionPicker(session: s, whisper: w),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('the pill whispers; the row still tags', (tester) async {
    final c = MentionTextController();
    final s = session(c);
    typeInto(c, '@');
    final whispered = <String>[];
    await tester.pumpWidget(host(
      s,
      MentionWhisper(
        onWhisper: (u) => whispered.add(u.id),
        readyOf: (id) => id != 'g',
        audience: const {'u'},
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Whisper'), findsNWidgets(3));
    await tester.tap(find.text('Whisper').first);
    expect(whispered, hasLength(1));
    expect(c.text, '@', reason: 'the pill does not tag');

    await tester.tap(find.text('Zeynep Oz'));
    await tester.pump();
    expect(c.text, '@zeynep ');

    final dir = Directory('build/design_preview')..createSync(recursive: true);
    typeInto(c, '@');
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    final img = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final bytes =
        await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
    File('${dir.path}/mention_whisper.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });

  testWidgets('no pill where whispers can not be sent', (tester) async {
    final c = MentionTextController();
    final s = session(c);
    typeInto(c, '@');
    await tester.pumpWidget(host(s, null));
    await tester.pumpAndSettle();
    expect(find.text('Whisper'), findsNothing);
  });
}
