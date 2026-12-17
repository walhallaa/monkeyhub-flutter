import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/l10n/generated/app_localizations.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/theme/theme_scope.dart';

const renderDir = '/private/tmp/claude-501/s/378835222719/scratchpad';

/// Hosts [child] in the app theme (daylight or midnight), localized, inside
/// a RepaintBoundary of [size]. Shared by the sheet/json/archive tests.
Widget themedHost(Widget child, {bool light = false, Size size = const Size(390, 760)}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: ThemeScope(
      controller: ThemeController(light ? BasicTheme.daylight() : BasicTheme.midnight()),
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(size: size),
          child: Center(
            child: RepaintBoundary(
              key: const ValueKey('shot'),
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: ColoredBox(
                  color: ThemeScope.of(context).background,
                  child: Material(type: MaterialType.transparency, child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> savePng(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  final image = boundary.toImageSync(pixelRatio: 2);
  await tester.runAsync(() async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$renderDir/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}
