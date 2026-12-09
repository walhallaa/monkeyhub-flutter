import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:monkeyhub/e2ee/e2ee_safety.dart';
import 'package:monkeyhub/e2ee/e2ee_service.dart';
import 'package:monkeyhub/l10n/generated/app_localizations.dart';
import 'package:monkeyhub/screens/safety_number_screen.dart';
import 'package:monkeyhub/screens/safety_scan_screen.dart';
import 'package:monkeyhub/theme/basic_theme.dart';
import 'package:monkeyhub/theme/theme_scope.dart';

const mine = '12345' '67890' '12345' '67890' '12345' '67890'
    '11111' '22222' '33333' '44444' '55555' '66666';

class _Safety extends Fake implements E2eeSafety {
  bool verified = false;
  @override
  Future<void> acknowledgeChange(String peerId) async {}
  @override
  Future<bool> isVerified(String peerId) async => verified;
  @override
  Future<void> setVerified(String peerId, bool v) async => verified = v;
}

class _Service extends Fake implements E2eeService {
  _Service(this.safety);
  @override
  final E2eeSafety safety;
  @override
  Future<({String peerId, String number})?> safetyNumber(String roomId) async =>
      (peerId: 'u2', number: mine);
}

Future<_Safety> _open(WidgetTester tester, String scans) async {
  final safety = _Safety();
  await tester.binding.setSurfaceSize(const Size(393, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ThemeScope(
      controller: ThemeController(BasicTheme.midnight()),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SafetyNumberScreen(
          service: _Service(safety),
          roomId: 'r',
          peerName: 'Ada',
          cameraBuilder: (context, onDetect) => Center(
            child: TextButton(
              key: const Key('fakeScan'),
              onPressed: () => onDetect(
                BarcodeCapture(barcodes: [Barcode(rawValue: scans)]),
              ),
              child: const Text('detect'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return safety;
}

Future<void> _scan(WidgetTester tester) async {
  await tester.tap(find.text('Scan code'));
  await tester.pump();
  // The viewfinder breathes forever, so settle by time, not by quiet.
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(find.byKey(const Key('fakeScan')));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  test('parse accepts exactly 60 digits', () {
    expect(SafetyScanScreen.parse(mine), mine);
    expect(SafetyScanScreen.parse('12345 67890 ' * 3 + '1' * 30), isNotNull);
    expect(SafetyScanScreen.parse('https://example.com'), isNull);
    expect(SafetyScanScreen.parse('123'), isNull);
  });

  test('both sides derive the QR value', () {
    final ask1 = Uint8List.fromList(List.filled(32, 1)), ask2 = Uint8List.fromList(List.filled(32, 2));
    final a = E2eeSafety.number(myId: 'a', myAsk: ask1, peerId: 'b', peerAsk: ask2);
    final b = E2eeSafety.number(myId: 'b', myAsk: ask2, peerId: 'a', peerAsk: ask1);
    expect(a, b);
    expect(SafetyScanScreen.parse(a), a);
  });

  testWidgets('a matching scan says so and offers to mark verified', (tester) async {
    final safety = await _open(tester, mine);
    await _scan(tester);
    expect(find.textContaining('codes match'), findsOneWidget);
    await tester.tap(find.text('Mark as verified').first);
    await tester.pumpAndSettle();
    expect(safety.verified, isTrue);
  });

  testWidgets('a different code warns', (tester) async {
    final safety = await _open(tester, '9' * 60);
    await _scan(tester);
    expect(find.textContaining('do not match'), findsOneWidget);
    expect(safety.verified, isFalse);
  });

  testWidgets('a QR that is not a safety number is ignored', (tester) async {
    await _open(tester, 'hello');
    await _scan(tester);
    expect(find.byKey(const Key('fakeScan')), findsOneWidget);
  });
}
