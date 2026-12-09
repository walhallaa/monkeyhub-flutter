import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../e2ee/e2ee_safety.dart';
import '../e2ee/e2ee_service.dart';
import '../l10n/generated/app_localizations.dart';
import '../theme/theme_scope.dart';
import '../widgets/ios_kit.dart';
import '../widgets/notice.dart';
import 'device_login_scan_screen.dart' show ScanCameraBuilder;
import 'safety_scan_screen.dart';

/// The safety number with a DM's other person (docs/design/e2ee.html 4.2, 15):
/// 60 digits and the same as a QR code, plus a local "verified" switch. Opening
/// it acknowledges a pending "safety number changed" notice.
class SafetyNumberScreen extends StatefulWidget {
  const SafetyNumberScreen({
    super.key,
    required this.service,
    required this.roomId,
    required this.peerName,
    this.cameraBuilder,
  });

  /// Handed to the scanner (tests, previews).
  final ScanCameraBuilder? cameraBuilder;

  final E2eeService service;
  final String roomId;
  final String peerName;

  @override
  State<SafetyNumberScreen> createState() => _SafetyNumberScreenState();
}

class _SafetyNumberScreenState extends State<SafetyNumberScreen> {
  ({String peerId, String number})? _data;
  bool _loaded = false;
  bool _verified = false;

  /// What the last scan said: null before any scan, true when the other
  /// person's code equals ours.
  bool? _scanMatch;

  E2eeSafety get _safety => widget.service.safety;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    ({String peerId, String number})? d;
    try {
      d = await widget.service.safetyNumber(widget.roomId);
    } catch (_) {}
    var v = false;
    if (d != null) {
      await _safety.acknowledgeChange(d.peerId);
      v = await _safety.isVerified(d.peerId);
    }
    if (!mounted) return;
    setState(() {
      _data = d;
      _verified = v;
      _loaded = true;
    });
  }

  Future<void> _toggle(bool on) async {
    final d = _data;
    if (d == null) return;
    setState(() => _verified = on);
    await _safety.setVerified(d.peerId, on);
  }

  Future<void> _scan() async {
    final d = _data;
    if (d == null) return;
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => SafetyScanScreen(cameraBuilder: widget.cameraBuilder),
      ),
    );
    if (scanned == null || !mounted) return;
    setState(() => _scanMatch = scanned == d.number);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    final d = _data;
    return IosPage(
      title: l10n.safetyVerifyTitle,
      subtitle: l10n.safetyExplain(widget.peerName),
      children: [
        if (!_loaded)
          const SizedBox(height: 120)
        else if (d == null)
          GroupedSection(
            children: [GroupedRow(title: l10n.safetyNeedsKeys, chevron: false)],
          )
        else ...[
          if (_scanMatch != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: _scanMatch!
                  ? Notice(
                      l10n.safetyScanMatch(widget.peerName),
                      tone: NoticeTone.success,
                      loud: true,
                      actionLabel: _verified ? null : l10n.safetyMarkVerified,
                      onAction: _verified ? null : () => _toggle(true),
                    )
                  : Notice(
                      l10n.safetyScanMismatch,
                      tone: NoticeTone.error,
                      loud: true,
                    ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
            child: Column(
              children: [
                Semantics(
                  label: l10n.safetyQrCaption,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: QrImageView(
                        data: d.number,
                        version: QrVersions.auto,
                        size: 180,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                for (var row = 0; row < 3; row++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(
                      E2eeSafety.groups(d.number)
                          .skip(row * 4)
                          .take(4)
                          .join('   '),
                      textAlign: TextAlign.center,
                      style: theme.body.copyWith(
                        color: theme.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          GroupedSection(
            children: [
              GroupedRow(
                icon: CupertinoIcons.qrcode_viewfinder,
                title: l10n.safetyScanCode,
                onTap: _scan,
              ),
              GroupedRow.toggle(
                title: l10n.safetyMarkVerified,
                value: _verified,
                onChanged: _toggle,
              ),
            ],
          ),
        ],
      ],
    );
  }
}
