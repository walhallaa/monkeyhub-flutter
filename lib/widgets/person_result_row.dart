import 'package:flutter/material.dart';

import '../backend/chat_api.dart';
import '../data/chat_repository.dart';
import '../family/family_service.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/chat_user.dart';
import '../models/enums.dart';
import '../screens/friend_request_draft_screen.dart';
import '../screens/navigation/open_room.dart';
import '../screens/profile_screen.dart';
import '../theme/theme_scope.dart';
import 'discover_rows.dart';
import 'ios_kit.dart';
import 'user_avatar.dart';

/// Somebody you looked for, with the one thing you can do about them: ask,
/// cancel, approve or open the DM. Search and the Contacts page both use it.
class PersonResultRow extends StatefulWidget {
  const PersonResultRow({
    super.key,
    required this.user,
    required this.repo,
    required this.api,
    required this.onChanged,
    this.contactName,
  });
  final ChatUser user;
  final ChatRepository repo;
  final ChatApi api;
  final VoidCallback onChanged;

  /// What the viewer's address book calls them (`ContactSync`): the title when
  /// known, with the @handle under it as ever.
  final String? contactName;
  @override
  State<PersonResultRow> createState() => _PersonResultRowState();
}

class _PersonResultRowState extends State<PersonResultRow> {
  bool _busy = false;

  String get _title => widget.contactName ?? widget.user.displayName;

  /// True when a grown-up is still holding this request — the viewer's own
  /// grown-up, never the other side's. Nothing here is actionable while that
  /// is true, so the row states a fact instead of offering a button the
  /// backend would refuse.
  bool get _heldByGrownUp => widget.user.awaitingGuardian;

  Future<void> _act() async {
    if (_busy || _heldByGrownUp) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    try {
      switch (widget.user.friendshipStatus) {
        case FriendshipStatus.none:
          if (!mounted) return;
          // AWAITED. Without this the `finally` below fired the instant the
          // route was pushed — so the refresh ran against a request that had
          // not been sent yet, and coming back from the draft screen left the
          // row still saying SEND REQUEST for someone it had just been sent
          // to. The refresh has to happen when the pushed route POPS.
          await nav.push(
            MaterialPageRoute(
              builder: (_) => FriendRequestDraftScreen(
                repo: widget.repo,
                api: widget.api,
                target: widget.user,
              ),
            ),
          );
          break;
        case FriendshipStatus.outgoingPending:
          await widget.repo.cancelDirectRequest(widget.user.id);
          break;
        case FriendshipStatus.incomingPending:
          final roomId = await widget.repo.approveDirectRequest(widget.user.id);
          if (!mounted) return;
          if (roomId != null) {
            openRoom(
              context,
              roomId: roomId,
              repo: widget.repo,
              api: widget.api,
            );
          }
          break;
        case FriendshipStatus.friend:
          final roomId = await widget.repo.openDmWith(widget.user);
          if (!mounted) return;
          openRoom(context, roomId: roomId, repo: widget.repo, api: widget.api);
          break;
      }
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onChanged();
      }
    }
  }

  String _actionLabel() {
    final l10n = AppLocalizations.of(context);
    // Beats every other state: whatever the row is, the answer right now is
    // "a grown-up has it".
    if (_heldByGrownUp) return l10n.searchScreenActionWithGrownUp;
    switch (widget.user.friendshipStatus) {
      case FriendshipStatus.none:
        // A child's request goes to their grown-up first, so promising to
        // "send" it would be a lie.
        return FamilyService.maybeInstance?.isChild == true
            ? l10n.searchScreenActionAskToAdd
            : l10n.searchScreenActionSendRequest;
      case FriendshipStatus.outgoingPending:
        return l10n.searchScreenActionCancel;
      case FriendshipStatus.incomingPending:
        return l10n.searchScreenActionApprove;
      case FriendshipStatus.friend:
        return l10n.searchScreenActionOpenDm;
    }
  }

  bool get _filled =>
      !_heldByGrownUp &&
      widget.user.friendshipStatus != FriendshipStatus.outgoingPending;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return SpringPress(
      scale: 0.98,
      haptic: false,
      semanticLabel: _title,
      // Also awaited: a request sent from the profile screen has to land back
      // here, for the same reason the button's own push does.
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProfileScreen(
              user: widget.user,
              repo: widget.repo,
              api: widget.api,
            ),
          ),
        );
        widget.onChanged();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: discoverCardDecoration(theme),
        child: Row(
          children: [
            UserAvatar(user: widget.user, size: 44, api: widget.api),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title,
                    style: theme.bodyEmph.copyWith(
                      color: theme.ink,
                      fontSize: 17,
                      fontStyle: FontStyle.normal,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '@${widget.user.username}',
                    style: groupedSubtitleStyle(theme),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // The App Store "Get" capsule — THE inline row pill: filled when
            // it does something new, quiet when it undoes something, greyed
            // when a grown-up holds it; its own spinner while it works.
            RowPillButton(
              label: _actionLabel(),
              filled: _filled,
              busy: _busy,
              onTap: _heldByGrownUp ? null : _act,
            ),
          ],
        ),
      ),
    );
  }
}
