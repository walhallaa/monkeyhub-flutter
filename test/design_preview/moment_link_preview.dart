// Design review: a highlight's link, as the sticker over a story and as the
// preview card on a words-only highlight.
//
//   flutter test test/design_preview/moment_link_preview.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/chat_api.dart';
import 'package:monkeyhub/backend/feed_api.dart';
import 'package:monkeyhub/models/moment.dart';
import 'package:monkeyhub/screens/feed/moment_viewer.dart';
import 'package:monkeyhub/services/link_preview_service.dart';
import 'package:monkeyhub/theme/theme_scope.dart';

import 'preview_kit.dart';

class _Api extends Fake implements ChatApi {
  @override
  Future<String?> getFileUrl(String storageId) async => null;
}

class _Feed extends Fake implements FeedApi {}

const _link = LinkPreview(
  url: 'https://www.reddit.com/r/aww/comments/abc/cat/',
  title: 'My cat learned to open every door in the house',
  description: 'He waits until we are asleep. 2.4k comments',
  siteName: 'reddit',
);

Moment _m({String? media, String? caption}) => Moment(
      id: 'm1',
      userId: 'u1',
      dayKey: '2026-12-10',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      expiresAt: DateTime.now().add(const Duration(hours: 22)),
      authorName: 'Ada',
      authorUsername: 'ada',
      mine: true,
      seen: true,
      caption: caption,
      mediaStorageId: media,
      mediaKind: media == null ? MomentMedia.none : MomentMedia.image,
      link: _link,
    );

Widget _opener(Moment m) => Builder(
      builder: (context) => Center(
        child: ElevatedButton(
          onPressed: () => showMomentViewer(
            context,
            moment: m,
            api: _Api(),
            feedApi: _Feed(),
            userId: 'u1',
          ),
          child: const Text('open'),
        ),
      ),
    );

void main() {
  setUpAll(loadPreviewFonts);
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  for (final id in ['basic', 'basic_daylight']) {
    testWidgets('stage sticker: $id', (tester) async {
      await snap(
        tester,
        previewApp(ThemeController.byId(id),
            _opener(_m(media: 's1', caption: 'look at him go'))),
        'moment_link_stage_$id.png',
        act: () async {
          await tester.tap(find.text('open'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        },
      );
    });
    testWidgets('card: $id', (tester) async {
      await snap(
        tester,
        previewApp(ThemeController.byId(id), _opener(_m())),
        'moment_link_card_$id.png',
        act: () async {
          await tester.tap(find.text('open'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        },
      );
    });
  }
}
