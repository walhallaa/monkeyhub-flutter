import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/l10n/generated/app_localizations.dart';
import 'package:monkeyhub/viewers/file_viewer_screen.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:monkeyhub/viewers/viewer_source.dart';

import 'text_viewer_host.dart';

void main() {
  Future<AppLocalizations> pumpViewer(
    WidgetTester tester,
    Uint8List bytes,
    String name, {
    void Function(Uint8List, String)? onSend,
  }) async {
    final source = ViewerSource.memory(bytes, fileName: name);
    await tester.pumpWidget(viewerHost(FileViewerScreen(
      source: source,
      kind: viewerKindFor(fileName: name),
      sendCopy: onSend == null
          ? null
          : (b, n, {replyTo}) => onSend(b, n),
    )));
    // The load future, the body's decode, the controller's post-frame notify.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return AppLocalizations.of(tester.element(find.byType(FileViewerScreen)));
  }

  testWidgets('a format with no body gets the no-preview panel, not a blank',
      (tester) async {
    final l10n = await pumpViewer(
        tester, Uint8List.fromList([1, 2, 0, 0, 9, 255, 0, 3]), 'blob.bin');
    expect(find.text(l10n.fileViewerNoPreviewTitle), findsOneWidget);
    expect(find.text(l10n.fileViewerShare), findsOneWidget);
    expect(find.text(l10n.fileViewerEdit), findsNothing);
  });

  testWidgets('a text file opens read-only with Edit offered and its name shown',
      (tester) async {
    final l10n = await pumpViewer(
        tester, Uint8List.fromList(utf8.encode('hello\nworld\n')), 'notes.txt');
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text(l10n.fileViewerEdit), findsOneWidget);
    expect(find.text(l10n.fileViewerEditedTag), findsNothing);

    await tester.tap(find.text(l10n.fileViewerEdit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(l10n.fileViewerDone), findsOneWidget);
  });

  testWidgets('an unplaced name whose bytes are text opens as text',
      (tester) async {
    final l10n = await pumpViewer(
        tester, Uint8List.fromList(utf8.encode('MIT License\n')), 'LICENSE');
    expect(find.text(l10n.fileViewerNoPreviewTitle), findsNothing);
    expect(find.text(l10n.fileViewerEdit), findsOneWidget);
  });
}
