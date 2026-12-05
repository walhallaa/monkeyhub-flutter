import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/backend/chat_api.dart';
import 'package:monkeyhub/backend/convex_client.dart';
import 'package:monkeyhub/services/link_preview_service.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/widgets/link_preview_card.dart';

import 'preview_kit.dart';

const _previews = [
  LinkPreview(
    url: 'https://preview.example/weekend',
    title: 'A weekend by the sea',
    siteName: 'Weekend notes',
  ),
  LinkPreview(url: 'https://shared.example/link'),
];

void main() {
  setUpAll(() async {
    await loadPreviewFonts();
  });
  for (final theme in [
    BasicTheme.midnight(),
    BasicTheme.rose(),
    BasicTheme.daylight(),
  ]) {
    testWidgets('${theme.id} link bubbles', (tester) async {
      await snap(
        tester,
        previewApp(
          theme,
          Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Shared links', style: theme.bodyEmph),
                    const SizedBox(height: 18),
                    for (final preview in _previews) ...[
                      SizedBox(
                        width: 310,
                        child: LinkPreviewCard(
                          preview: preview,
                          api: ChatApi(ConvexBackend.instance),
                          isMine: true,
                          insideBubble: false,
                          onTap: (_) {},
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        'link_bubbles_${theme.id}.png',
        size: const Size(393, 400),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
