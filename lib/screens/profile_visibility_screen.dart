import 'package:flutter/cupertino.dart'
    show CupertinoActivityIndicator, CupertinoIcons;
import 'package:flutter/material.dart';

import '../backend/chat_api.dart';
import '../data/chat_repository.dart';
import '../data/settings_store.dart';
import '../e2ee/e2ee.dart' show E2ee;
import '../l10n/generated/app_localizations.dart';
import '../models/chat_user.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../theme/theme_scope.dart';
import 'e2ee_key_sheets.dart';
import '../widgets/account_kit.dart';
import '../widgets/ios_kit.dart';
import '../widgets/labeled_field.dart' show FormErrorBanner;

/// Visibility & privacy preferences, grouped into PROFILE / MESSAGES / PEOPLE.
///
/// Most fields are tri-state visibility (public / friends / nobody). FRIEND
/// REQUESTS is binary (anyone / nobody). SHOW READ RECEIPTS is a local-only
/// bool living in [SettingsStore] — everything else is server-stored on
/// `users.visibility`.
class ProfileVisibilityScreen extends StatefulWidget {
  const ProfileVisibilityScreen({
    super.key,
    required this.repo,
    required this.api,
    this.readOnly = false,
  });
  final ChatRepository repo;
  final ChatApi api;

  /// Child accounts see their settings but can't change them — these are
  /// guardian-controlled, and `users.updateVisibility` refuses them outright
  /// on the backend. Showing the values honestly beats hiding the screen:
  /// a child should be able to see what their grown-ups can see.
  final bool readOnly;

  @override
  State<ProfileVisibilityScreen> createState() => _ProfileVisibilityScreenState();
}

class _ProfileVisibilityScreenState extends State<ProfileVisibilityScreen> {
  ProfileVisibility _vis = ProfileVisibility();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _hydrate();
    SettingsStore.instance.addListener(_onSettings);
  }

  @override
  void dispose() {
    SettingsStore.instance.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  Future<void> _hydrate() async {
    final me = widget.repo.userId;
    if (me == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final self = await widget.api.getProfile(me, viewerUserId: me);
      if (!mounted) return;
      setState(() {
        _vis = self?.visibility ?? ProfileVisibility();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _patch({
    FieldVisibility? avatar,
    FieldVisibility? status,
    FieldVisibility? lastSeen,
    FieldVisibility? seen,
    FieldVisibility? friendRequests,
    FieldVisibility? feed,
    FieldVisibility? points,
    FieldVisibility? puzzle,
    FieldVisibility? pointsPast,
    bool? vanishShareReads,
  }) async {
    final me = widget.repo.userId;
    if (me == null || widget.readOnly) return;
    setState(() {
      _saving = true;
      _vis = _vis.copyWith(
        avatar: avatar,
        status: status,
        lastSeen: lastSeen,
        seen: seen,
        friendRequests: friendRequests,
        feed: feed,
        points: points,
        puzzle: puzzle,
        pointsPast: pointsPast,
        vanishShareReads: vanishShareReads,
      );
    });
    try {
      await widget.api.updateVisibility(
        userId: me,
        avatar: avatar,
        status: status,
        lastSeen: lastSeen,
        seen: seen,
        friendRequests: friendRequests,
        feed: feed,
        points: points,
        puzzle: puzzle,
        pointsPast: pointsPast,
        vanishShareReads: vanishShareReads,
      );
    } catch (_) {/* leave optimistic state; user can retry */} finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final ro = widget.readOnly;
    return IosPage(
      title: l10n.acctRowVisibility,
      subtitle: l10n.pvSubtitle,
      actions: [
        // Every choice saves itself; this is the only sign one is in flight.
        AnimatedOpacity(
          opacity: _saving ? 1 : 0,
          duration: theme.motionFast,
          child: SizedBox(
            width: 18,
            height: 18,
            child: CupertinoActivityIndicator(radius: 9, color: theme.inkMuted),
          ),
        ),
      ],
      slivers: _loading
          ? [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CupertinoActivityIndicator(color: theme.inkMuted),
                ),
              ),
            ]
          : readableSlivers(context, [
              if (ro) ...[
                SoftNote(
                  icon: CupertinoIcons.shield_lefthalf_fill,
                  tone: theme.accent,
                  title: l10n.pvSupervisedTitle,
                  text: l10n.profileVisibilityScreenSupervisedBody,
                ),
                const SizedBox(height: 24),
              ],
              InsetGroup(
                header: l10n.pvSectionProfile,
                children: [
                  _Row(
                    theme: theme,
                    label: l10n.pvAvatar,
                    desc: l10n.pvAvatarDesc,
                    value: _vis.avatar,
                    onChanged: (v) => _patch(avatar: v),
                    enabled: !ro,
                  ),
                  _Row(
                    theme: theme,
                    label: l10n.pvOnline,
                    desc: l10n.pvOnlineDesc,
                    value: _vis.status,
                    onChanged: (v) => _patch(status: v),
                    enabled: !ro,
                  ),
                  _Row(
                    theme: theme,
                    label: l10n.pvLastSeen,
                    desc: l10n.pvLastSeenDesc,
                    value: _vis.lastSeen,
                    onChanged: (v) => _patch(lastSeen: v),
                    enabled: !ro,
                  ),
                ],
              ),
              InsetGroup(
                header: l10n.pvSectionMessages,
                // What the read-receipts switch costs, under the section as
                // iOS puts such notes — not wedged inside the plate.
                footer: l10n.pvShowReceiptsHint,
                children: [
                  _Row(
                    theme: theme,
                    label: l10n.pvSendReceipts,
                    desc: l10n.pvSendReceiptsDesc,
                    value: _vis.seen,
                    onChanged: (v) => _patch(seen: v),
                    enabled: !ro,
                  ),
                  // On or off is a switch, not a two-segment control.
                  GroupedRow.toggle(
                    title: l10n.pvShowReceipts,
                    subtitle: l10n.pvShowReceiptsDesc,
                    value: SettingsStore.instance.viewReadReceipts,
                    onChanged: (v) {
                      SettingsStore.instance.setViewReadReceipts(v);
                    },
                  ),
                  GroupedRow.toggle(
                    title: l10n.pvGenerateLinkPreviews,
                    subtitle: l10n.pvGenerateLinkPreviewsDesc,
                    value: SettingsStore.instance.generateLinkPreviews,
                    onChanged: (v) {
                      SettingsStore.instance.setGenerateLinkPreviews(v);
                    },
                  ),
                ],
              ),
              // Only for someone who hides "seen": a vanishing message waits
              // for the people it was sent to, so this is the one switch that
              // lets their reads start its 10 second clock. Off until chosen.
              AnimatedSize(
                duration: MotionScope.of(context)
                    .d(const Duration(milliseconds: 280)),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _vis.seen != FieldVisibility.nobody
                    ? const SizedBox(width: double.infinity)
                    : InsetGroup(
                        footer:
                            '${l10n.privacyVanishShareReadsFootnote}\n${l10n.privacyVanishShareReadsAnytime}',
                        children: [
                          GroupedRow.toggle(
                            title: l10n.privacyVanishShareReadsTitle,
                            value: _vis.vanishShareReads,
                            onChanged: ro
                                ? null
                                : (v) {
                                    _patch(vanishShareReads: v);
                                  },
                          ),
                        ],
                      ),
              ),
              InsetGroup(
                header: l10n.pvSectionPeople,
                children: [
                  _RowBinary(
                    theme: theme,
                    label: l10n.pvFriendRequests,
                    desc: l10n.pvFriendRequestsDesc,
                    value: _vis.friendRequests,
                    onChanged: (v) => _patch(friendRequests: v),
                    enabled: !ro,
                  ),
                ],
              ),
              InsetGroup(
                header: l10n.pvSectionFeed,
                children: [
                  _RowFeed(
                    theme: theme,
                    label: l10n.pvHighlights,
                    desc: l10n.pvHighlightsDesc,
                    value: _vis.feed,
                    onChanged: (v) => _patch(feed: v),
                    enabled: !ro,
                  ),
                  _RowFeed(
                    theme: theme,
                    label: l10n.pvPoints,
                    desc: l10n.pvPointsDesc,
                    value: _vis.points,
                    onChanged: (v) => _patch(points: v),
                    enabled: !ro,
                  ),
                  _RowFeed(
                    theme: theme,
                    label: l10n.pvPuzzle,
                    desc: l10n.pvPuzzleDesc,
                    value: _vis.puzzle,
                    onChanged: (v) => _patch(puzzle: v),
                    enabled: !ro,
                  ),
                  _RowFeed(
                    theme: theme,
                    label: l10n.pvPast,
                    desc: l10n.pvPastDesc,
                    value: _vis.pointsPast,
                    onChanged: (v) => _patch(pointsPast: v),
                    enabled: !ro,
                  ),
                ],
              ),
              // Local to this device (not on `users.visibility`), so they stay
              // usable while the server fields are read-only.
              InsetGroup(
                header: l10n.privacyDeviceHeader,
                children: [
                  GroupedRow.toggle(
                    title: l10n.privacyHideInSwitcherTitle,
                    subtitle: l10n.privacyHideInSwitcherDesc,
                    value: SettingsStore.instance.hideInSwitcher,
                    onChanged: (v) {
                      SettingsStore.instance.setHideInSwitcher(v);
                    },
                  ),
                  GroupedRow.toggle(
                    title: l10n.privacyIncognitoKeyboardTitle,
                    subtitle: l10n.privacyIncognitoKeyboardDesc,
                    value: SettingsStore.instance.incognitoKeyboard,
                    onChanged: (v) {
                      SettingsStore.instance.setIncognitoKeyboard(v);
                    },
                  ),
                ],
              ),
              // Beta, off until chosen: see `lib/e2ee/e2ee_service.dart`. Only
              // where the native crypto exists.
              if (E2ee.isSupported)
                InsetGroup(
                  header: l10n.privacyEncryptionHeader,
                  children: [
                    GroupedRow.toggle(
                      title: l10n.privacyEncryptedDmsTitle,
                      subtitle: l10n.privacyEncryptedDmsDesc,
                      value: SettingsStore.instance.encryptedDms,
                      onChanged: (v) {
                        SettingsStore.instance.setEncryptedDms(v);
                      },
                    ),
                    if (SettingsStore.instance.encryptedDms &&
                        widget.repo.e2eeService != null)
                      E2eeKeyRow(service: widget.repo.e2eeService!),
                  ],
                ),
              if (_error != null) FormErrorBanner(_error!),
            ]),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.theme,
    required this.label,
    required this.desc,
    required this.child,
  });
  final AppTheme theme;
  final String label;
  final String desc;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: groupedTitleStyle(theme),
          ),
          const SizedBox(height: 2),
          Text(
            desc,
            style: groupedSubtitleStyle(theme),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.theme,
    required this.label,
    required this.desc,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final AppTheme theme;
  final String label;
  final String desc;
  final FieldVisibility value;
  final ValueChanged<FieldVisibility> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _Field(
      theme: theme,
      label: label,
      desc: desc,
      child: _Seg<FieldVisibility>(
        theme: theme,
        options: [
          (FieldVisibility.public, AppLocalizations.of(context).pvEveryone),
          (FieldVisibility.friends, AppLocalizations.of(context).pvFriends),
          (FieldVisibility.nobody, AppLocalizations.of(context).pvNobody),
        ],
        value: value,
        onChanged: onChanged,
        enabled: enabled,
      ),
    );
  }
}

class _RowBinary extends StatelessWidget {
  const _RowBinary({
    required this.theme,
    required this.label,
    required this.desc,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final AppTheme theme;
  final String label;
  final String desc;
  final FieldVisibility value;
  final ValueChanged<FieldVisibility> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _Field(
      theme: theme,
      label: label,
      desc: desc,
      child: _Seg<FieldVisibility>(
        theme: theme,
        options: [
          // "Everyone", the same word the other rows use for the same idea.
          (FieldVisibility.public, AppLocalizations.of(context).pvEveryone),
          (FieldVisibility.nobody, AppLocalizations.of(context).pvNobody),
        ],
        value: value == FieldVisibility.friends ? FieldVisibility.public : value,
        onChanged: onChanged,
        enabled: enabled,
      ),
    );
  }
}

/// A friends-or-nobody row, for the three Feed keys.
///
/// Distinct from [_RowBinary], which offers ANYONE or nobody. The Feed board
/// fans out over accepted friendships and nothing else, so "anyone" is not an
/// option it could honour — the server refuses to store it — and offering it
/// here would be a control that silently does nothing.
class _RowFeed extends StatelessWidget {
  const _RowFeed({
    required this.theme,
    required this.label,
    required this.desc,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final AppTheme theme;
  final String label;
  final String desc;
  final FieldVisibility value;
  final ValueChanged<FieldVisibility> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _Field(
      theme: theme,
      label: label,
      desc: desc,
      child: _Seg<FieldVisibility>(
        theme: theme,
        options: [
          (FieldVisibility.friends, AppLocalizations.of(context).pvFriends),
          (FieldVisibility.nobody, AppLocalizations.of(context).pvNobody),
        ],
        // A stored "public" from some future client collapses to friends
        // rather than leaving the segment showing neither option selected.
        value: value == FieldVisibility.public ? FieldVisibility.friends : value,
        onChanged: onChanged,
        enabled: enabled,
      ),
    );
  }
}

/// The rows' choice control: THE shared segmented control, fed this
/// screen's `(value, label)` pairs. [enabled] false (a supervised child)
/// still shows what is set, but only a grown-up can move it.
class _Seg<T> extends StatelessWidget {
  const _Seg({
    required this.theme,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final AppTheme theme;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => IosSegmentedControl<T>(
        segments: [
          for (final o in options) IosSegment<T>(value: o.$1, label: o.$2),
        ],
        value: value,
        onChanged: enabled
            ? (v) {
                if (v != value) onChanged(v);
              }
            : null,
      );
}
