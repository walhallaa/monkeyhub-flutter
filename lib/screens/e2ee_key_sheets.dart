import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../e2ee/e2ee_identity.dart';
import '../e2ee/e2ee_service.dart';
import '../l10n/generated/app_localizations.dart';
import '../l10n/text_case.dart';
import '../theme/theme_scope.dart';
import '../widgets/adaptive_sheet.dart';
import '../widgets/app_toast.dart';
import '../widgets/destructive_sheet.dart';
import '../widgets/ios_kit.dart';
import '../widgets/sheet_kit.dart';

/// The account encryption key row in Privacy settings (docs/design/e2ee.html
/// 4.2, 8.1, 8.2, 14): this device holds it, or needs linking, plus the way out
/// (restore with the recovery phrase, link with another device, reset).
/// Built only while Encrypted DMs is on; says nothing on a device that cannot
/// keep keys.
class E2eeKeyRow extends StatefulWidget {
  const E2eeKeyRow({super.key, required this.service});
  final E2eeService service;

  @override
  State<E2eeKeyRow> createState() => _E2eeKeyRowState();
}

class _E2eeKeyRowState extends State<E2eeKeyRow> {
  bool? _backedUp;

  E2eeService get _s => widget.service;

  @override
  void initState() {
    super.initState();
    _s.addListener(_onStatus);
    // Post-frame, like the rest of first run: it is idempotent and does nothing
    // while the feature is off.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_s.ensureReady());
    });
    unawaited(_loadBackup());
  }

  @override
  void dispose() {
    _s.removeListener(_onStatus);
    super.dispose();
  }

  void _onStatus() {
    if (!mounted) return;
    setState(() {});
    unawaited(_loadBackup());
  }

  Future<void> _loadBackup() async {
    final st = _s.status;
    if (st != E2eeStatus.ready && st != E2eeStatus.needsLink) return;
    try {
      final has = await _s.identity.hasPhraseBackup();
      if (mounted && has != _backedUp) setState(() => _backedUp = has);
    } catch (_) {}
  }

  Future<void> _tap() async {
    final l10n = AppLocalizations.of(context);
    switch (_s.status) {
      case E2eeStatus.needsLink:
        final choice = await showIosActionSheet<_KeyAction>(
          context,
          title: l10n.e2eeKeyTitle,
          message: l10n.e2eeKeyNeedsLinkDesc,
          cancelLabel: l10n.destructiveSheetCancelButtonLabel,
          actions: [
            if (_backedUp == true)
              IosSheetAction(
                label: l10n.e2eeActionRestore,
                value: _KeyAction.restore,
              ),
            IosSheetAction(label: l10n.e2eeActionLink, value: _KeyAction.link),
            IosSheetAction(
              label: l10n.e2eeActionReset,
              value: _KeyAction.reset,
              destructive: true,
            ),
          ],
        );
        if (!mounted || choice == null) return;
        switch (choice) {
          case _KeyAction.restore:
            await _phrase(restore: true);
          case _KeyAction.link:
            await _link();
          case _KeyAction.reset:
            await _reset();
        }
      case E2eeStatus.ready:
        if (_backedUp == false) await _phrase(restore: false);
      case E2eeStatus.failed:
        unawaited(_s.resumeAfterIdentity());
      case E2eeStatus.idle:
      case E2eeStatus.starting:
      case E2eeStatus.noKeys:
        break;
    }
  }

  Future<void> _phrase({required bool restore}) async {
    final toast = AppToast.of(context);
    final l10n = AppLocalizations.of(context);
    final done = await showAdaptiveSheet<bool>(
      context,
      builder: (_) => E2eePhraseSheet(identity: _s.identity, restore: restore),
    );
    if (done != true) return;
    toast.show(
      restore ? l10n.e2eeKeyReadyToast : l10n.e2eeBackupDone,
      tone: ToastTone.success,
    );
    unawaited(_loadBackup());
  }

  Future<void> _link() async {
    final toast = AppToast.of(context);
    final l10n = AppLocalizations.of(context);
    final done = await showAdaptiveSheet<bool>(
      context,
      builder: (_) => E2eeLinkSheet(identity: _s.identity),
    );
    if (done == true) toast.show(l10n.e2eeKeyReadyToast, tone: ToastTone.success);
  }

  Future<void> _reset() async {
    final toast = AppToast.of(context);
    final l10n = AppLocalizations.of(context);
    final ok = await showConfirmSheet(
      context,
      headline: l10n.e2eeResetTitle,
      body: l10n.e2eeResetBody,
      confirmLabel: l10n.e2eeResetButton,
      icon: CupertinoIcons.lock_rotation,
    );
    if (!ok) return;
    try {
      await _s.identity.resetEncryption();
      toast.show(l10n.e2eeResetDone, tone: ToastTone.success);
    } catch (e) {
      toast.show(e2eeIdentityMessage(l10n, e), tone: ToastTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final st = _s.status;
    if (st == E2eeStatus.noKeys) return const SizedBox.shrink();
    final (value, subtitle) = switch (st) {
      E2eeStatus.ready => (
          l10n.e2eeKeyStateReady,
          _backedUp == null
              ? null
              : (_backedUp! ? l10n.e2eeKeyBackedUp : l10n.e2eeKeyNotBackedUp),
        ),
      E2eeStatus.needsLink => (
          l10n.e2eeKeyStateNeedsLink,
          l10n.e2eeKeyNeedsLinkDesc,
        ),
      _ => (l10n.e2eeKeyStateWorking, null),
    };
    final actionable = st == E2eeStatus.needsLink ||
        st == E2eeStatus.failed ||
        (st == E2eeStatus.ready && _backedUp == false);
    return GroupedRow(
      title: l10n.e2eeKeyTitle,
      subtitle: subtitle,
      value: value,
      icon: CupertinoIcons.lock_shield,
      tone: TileTone.green,
      onTap: actionable ? _tap : null,
    );
  }
}

enum _KeyAction { restore, link, reset }

/// A short sentence for a failed recovery or link step.
String e2eeIdentityMessage(AppLocalizations l10n, Object e) {
  if (e is E2eeIdentityException) {
    return switch (e.code) {
      E2eeIdentityException.badPhraseFormat => l10n.e2eeErrBadFormat,
      E2eeIdentityException.wrongPhrase => l10n.e2eeErrWrongPhrase,
      E2eeIdentityException.noBackup => l10n.e2eeErrNoBackup,
      E2eeIdentityException.notHolder => l10n.e2eeErrNotHolder,
      E2eeIdentityException.askMismatch => l10n.e2eeErrMismatch,
      E2eeIdentityException.linkDenied => l10n.e2eeLinkDenied,
      E2eeIdentityException.linkExpired => l10n.e2eeLinkExpired,
      _ => l10n.e2eeErrGeneric,
    };
  }
  return l10n.e2eeErrGeneric;
}

/// Asks for the 12-word recovery phrase and either restores the key with it
/// ([restore]) or backs the key up under it. Pops true on success; a wrong
/// phrase shows an error and persists nothing.
class E2eePhraseSheet extends StatefulWidget {
  const E2eePhraseSheet({
    super.key,
    required this.identity,
    required this.restore,
  });
  final E2eeIdentity identity;
  final bool restore;

  @override
  State<E2eePhraseSheet> createState() => _E2eePhraseSheetState();
}

class _E2eePhraseSheetState extends State<E2eePhraseSheet> {
  final _phrase = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phrase.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _phrase.text.trim().isEmpty) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.restore) {
        await widget.identity.restoreWithPhrase(_phrase.text);
      } else {
        await widget.identity.backUpWithPhrase(_phrase.text);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e2eeIdentityMessage(l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    return SheetFrame(
      title: sentenceCaseOf(
        context,
        widget.restore ? l10n.e2eeActionRestore : l10n.e2eeActionBackup,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.restore ? l10n.e2eeRestoreBody : l10n.e2eeBackupBody,
            textAlign: TextAlign.center,
            style: theme.bodySoft.copyWith(color: theme.inkMuted),
          ),
          const SizedBox(height: 18),
          SheetTextField(
            controller: _phrase,
            hint: l10n.e2eePhraseHint,
            autofocus: true,
            minLines: 2,
            maxLines: 3,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.none,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            FormErrorBanner(_error!),
          ],
          const SizedBox(height: 18),
          SheetActionButton(
            label: widget.restore ? l10n.e2eeRestoreButton : l10n.e2eeBackupButton,
            busy: _busy,
            onTap: _submit,
          ),
        ],
      ),
    );
  }
}

/// Shows the device-link QR (design 8.2) and waits for another signed-in device
/// to scan and approve it. Pops true once the key arrived and was adopted.
class E2eeLinkSheet extends StatefulWidget {
  const E2eeLinkSheet({super.key, required this.identity});
  final E2eeIdentity identity;

  @override
  State<E2eeLinkSheet> createState() => _E2eeLinkSheetState();
}

class _E2eeLinkSheetState extends State<E2eeLinkSheet> {
  E2eeLinkSession? _session;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _session?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    final l10n = AppLocalizations.of(context);
    try {
      final session = await widget.identity.startLink();
      if (!mounted) {
        session.cancel();
        return;
      }
      setState(() => _session = session);
      await session.done;
      if (mounted) {
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _session = null;
        _error = e2eeIdentityMessage(l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    final session = _session;
    return SheetFrame(
      title: sentenceCaseOf(context, l10n.e2eeLinkTitle),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.e2eeLinkBody,
            textAlign: TextAlign.center,
            style: theme.bodySoft.copyWith(color: theme.inkMuted),
          ),
          const SizedBox(height: 18),
          if (session != null)
            Center(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  // Needs real contrast to scan: always white.
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: QrImageView(
                  data: session.uri,
                  version: QrVersions.auto,
                  size: 200,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
          const SizedBox(height: 14),
          if (_error != null) ...[
            FormErrorBanner(_error!),
            const SizedBox(height: 14),
            SheetActionButton(
              label: l10n.e2eeActionLink,
              tonal: true,
              onTap: _start,
            ),
          ] else
            Text(
              l10n.e2eeLinkWaiting,
              textAlign: TextAlign.center,
              style: theme.bodySoft.copyWith(color: theme.inkMuted),
            ),
        ],
      ),
    );
  }
}
