import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:monkeyhub/l10n/generated/app_localizations.dart';
import 'package:monkeyhub/theme/app_theme.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/theme/theme_scope.dart';
import 'package:monkeyhub/viewers/viewer_controller.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:monkeyhub/viewers/viewer_source.dart';

const shotDir = '/private/tmp/claude-501/s/378835222719/scratchpad';

/// Real glyphs instead of the test font's blocks, so a PNG can be read.
Future<void> loadShotFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  const dir = '/System/Library/Fonts/Supplemental';
  if (!Directory(dir).existsSync()) return;
  for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay', 'Roboto']) {
    final l = FontLoader(family);
    for (final f in ['Arial.ttf', 'Arial Bold.ttf', 'Arial Italic.ttf']) {
      l.addFont(Future.value(ByteData.sublistView(File('$dir/$f').readAsBytesSync())));
    }
    await l.load();
  }
  await GoogleFonts.pendingFonts([
    GoogleFonts.jetBrainsMono(),
    GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700),
  ]);
}

ViewerBodyContext viewerCtx(
  Uint8List bytes,
  String name,
  ViewerKind kind,
  ViewerController controller,
) =>
    ViewerBodyContext(
      bytes: bytes,
      source: ViewerSource.memory(bytes, fileName: name),
      kind: kind,
      controller: controller,
    );

ViewerController newController() => ViewerController(openNested: (_) {});

/// The app theme + localisations around [child], sized like a phone by
/// default.
Widget viewerHost(Widget child,
    {AppTheme? theme, Size size = const Size(390, 760), GlobalKey? boundary}) {
  final t = theme ?? BasicTheme.midnight();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: ThemeScope(
      controller: ThemeController(t),
      child: MediaQuery(
        data: MediaQueryData(size: size),
        child: RepaintBoundary(
          key: boundary,
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: ColoredBox(color: t.background, child: child),
          ),
        ),
      ),
    ),
  );
}

Future<void> writeShot(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$shotDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// Lets real isolates (re_editor's highlighter, `compute`) finish, then
/// pumps their results in.
Future<void> settle(WidgetTester tester, {int ms = 600}) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms ~/ 4)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}
