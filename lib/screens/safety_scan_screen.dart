import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/theme_scope.dart';
import '../ui/foundation/caps.dart';
import '../widgets/glass_buttons.dart';
import '../widgets/liquid_glass.dart' show GlassTone;
import '../widgets/scan_frame_overlay.dart';
import 'device_login_scan_screen.dart' show ScanCameraBuilder;

/// Scans the other person's safety number QR. Pops with the 60 digits it read,
/// and never judges them: [SafetyNumberScreen] holds our number and says
/// whether they match. A QR that is not a safety number is ignored and the
/// camera keeps looking.
///
/// Laid out like the device-link scanner: full-bleed camera, a viewfinder, a
/// glass back button top-left and a hint under the frame.
class SafetyScanScreen extends StatefulWidget {
  const SafetyScanScreen({super.key, this.cameraBuilder});

  /// Replaces the camera layer (tests, previews).
  final ScanCameraBuilder? cameraBuilder;

  /// The digits of a safety number out of a scanned value, or null when it is
  /// not one (a different QR entirely).
  static String? parse(String raw) {
    final digits = raw.replaceAll(RegExp(r'[\s-]'), '');
    return RegExp(r'^\d{60}$').hasMatch(digits) ? digits : null;
  }

  @override
  State<SafetyScanScreen> createState() => _SafetyScanScreenState();
}

class _SafetyScanScreenState extends State<SafetyScanScreen> {
  MobileScannerController? _scanner;
  bool _detected = false;

  @override
  void initState() {
    super.initState();
    if (widget.cameraBuilder == null && Caps.nativeMobile) {
      _scanner = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [BarcodeFormat.qrCode],
      );
    }
  }

  @override
  void dispose() {
    _scanner?.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_detected) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      final digits = raw == null ? null : SafetyScanScreen.parse(raw);
      if (digits == null) continue;
      _detected = true;
      HapticFeedback.mediumImpact();
      setState(() {});
      Navigator.of(context).pop(digits);
      return;
    }
  }

  Widget _camera(BuildContext context) {
    final theme = ThemeScope.of(context);
    final builder = widget.cameraBuilder;
    if (builder != null) return builder(context, _onDetect);
    final controller = _scanner;
    if (controller == null) return _noCamera(context);
    return MobileScanner(
      controller: controller,
      onDetect: _onDetect,
      errorBuilder: (context, error) => Container(
        color: theme.surfaceSunken,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Text(
          AppLocalizations.of(context).safetyScanNoCamera,
          style: theme.bodySoft,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _noCamera(BuildContext context) {
    final theme = ThemeScope.of(context);
    return Container(
      color: theme.surfaceSunken,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Text(
        AppLocalizations.of(context).safetyScanNoCamera,
        style: theme.bodySoft,
        textAlign: TextAlign.center,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final media = MediaQuery.of(context);
    final hasCamera = widget.cameraBuilder != null || _scanner != null;
    return Scaffold(
      backgroundColor: const Color(0xFF050507),
      body: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(child: _camera(context)),
            if (hasCamera)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: ScanFrameOverlay(active: !_detected, detected: _detected),
                  ),
                ),
              ),
            Positioned(
              top: media.padding.top + 4,
              left: 12,
              height: 44,
              child: const GlassBackButton(tone: GlassTone.media, closes: false),
            ),
            if (hasCamera)
              Positioned(
                left: 32,
                right: 32,
                bottom: media.padding.bottom + 40,
                child: Text(
                  l10n.safetyScanHint,
                  textAlign: TextAlign.center,
                  style: theme.body.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
