import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monkeyhub/l10n/generated/app_localizations.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/theme/theme_scope.dart';
import 'package:monkeyhub/viewers/pdf/pdf_body.dart';
import 'package:monkeyhub/viewers/viewer_controller.dart';
import 'package:monkeyhub/viewers/viewer_kind.dart';
import 'package:monkeyhub/viewers/viewer_source.dart';

/// Hand-built one-page PDF so the test needs no fixture file.
Uint8List tinyPdf() {
  final objs = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    '<< /Length 44 >>\nstream\nBT /F1 24 Tf 40 300 Td (Hello PDF) Tj ET\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final b = StringBuffer('%PDF-1.4\n');
  final offs = <int>[];
  for (var i = 0; i < objs.length; i++) {
    offs.add(b.length);
    b.write('${i + 1} 0 obj\n${objs[i]}\nendobj\n');
  }
  final x = b.length;
  b.write('xref\n0 ${objs.length + 1}\n0000000000 65535 f \n');
  for (final o in offs) {
    b.write('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  b.write('trailer\n<< /Size ${objs.length + 1} /Root 1 0 R >>\nstartxref\n$x\n%%EOF');
  return Uint8List.fromList(latin1.encode(b.toString()));
}

void main() {
  testWidgets('PdfBody mounts and configures find', (tester) async {
    final controller = ViewerController(openNested: (_) {});
    final bytes = tinyPdf();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ThemeScope(
        controller: ThemeController(BasicTheme.midnight()),
        child: SizedBox(
          width: 400,
          height: 700,
          child: PdfBody(
            ctx: ViewerBodyContext(
              bytes: bytes,
              source: ViewerSource.memory(bytes, fileName: 'a.pdf'),
              kind: ViewerKind.pdf,
              controller: controller,
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(controller.find, isNotNull);
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(seconds: 60)));
}
