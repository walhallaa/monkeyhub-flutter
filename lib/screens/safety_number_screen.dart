import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../e2ee/e2ee_safety.dart';
import '../e2ee/e2ee_service.dart';
import '../l10n/generated/app_localizations.dart';
import '../theme/theme_scope.dart';
import '../widgets/ios_kit.dart';

/// The safety number with a DM's other person (docs/design/e2ee.html 4.2, 15):
/// 60 digits and the same as a QR code, plus a local "verified" switch. Opening
/// it acknowledges a pending "safety number changed" notice.
class SafetyNumberScreen extends StatefulWidget {
  const SafetyNumberScreen({
    super.key,
    required this.service,
    required this.roomId,
    required this.peerName,
  });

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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    final d = _data;
    return IosPage(
      title: l10n.safetyVerifyTitle,
      subtitle: l10n.safetyVerifySubtitle(widget.peerName),
      children: [
        if (!_loaded)
          const SizedBox(height: 120)
        else if (d == null)
          GroupedSection(
            children: [GroupedRow(title: l10n.safetyNeedsKeys, chevron: false)],
          )
        else ...[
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
