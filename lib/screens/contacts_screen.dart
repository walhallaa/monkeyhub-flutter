import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:share_plus/share_plus.dart';

import '../auth/session_store.dart';
import '../backend/chat_api.dart';
import '../contacts/contact_sync.dart';
import '../contacts/device_contacts.dart';
import '../contacts/related_user.dart';
import '../data/chat_repository.dart';
import '../invites/invite_link.dart' show kInviteSiteUrl;
import '../l10n/generated/app_localizations.dart';
import '../models/chat_user.dart';
import '../theme/app_theme.dart';
import '../theme/theme_scope.dart';
import '../widgets/account_kit.dart';
import '../widgets/app_toast.dart';
import '../widgets/discover_rows.dart';
import '../widgets/ios_kit.dart';
import '../widgets/person_result_row.dart';
import '../widgets/search_field.dart' show SearchField;
import '../widgets/user_avatar.dart';

/// The address book: who in it is on MonkeyHub, and an invite for the rest.
/// Off until turned on here (docs/design/contact-sync.md).
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({
    super.key,
    required this.repo,
    required this.api,
    this.sync,
  });

  final ChatRepository repo;
  final ChatApi api;

  /// A test's own; the app's otherwise.
  final ContactSync? sync;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen>
    with WidgetsBindingObserver {
  final _q = TextEditingController();
  String _query = '';
  bool _busy = false;

  /// The system said no to the tap on Turn on.
  bool _refused = false;

  ContactSync get _sync => widget.sync ?? ContactSync.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sync.addListener(_onChange);
    widget.repo.addListener(_onChange);
    unawaited(_sync.open(widget.repo.userId, widget.api));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sync.removeListener(_onChange);
    widget.repo.removeListener(_onChange);
    _q.dispose();
    super.dispose();
  }

  /// Back from Settings, where the permission may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_refused) setState(() => _refused = false);
    if (_sync.denied) unawaited(_sync.refresh(widget.api, force: true));
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _turnOn() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await _sync.turnOn(widget.api);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refused = result == ContactSyncResult.denied;
    });
    if (result == ContactSyncResult.failed) _failed();
  }

  Future<void> _turnOff() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await _sync.turnOff(widget.api);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) _failed();
  }

  void _failed() => showAppToast(
        context,
        AppLocalizations.of(context).contactsFailed,
        tone: ToastTone.danger,
      );

  Future<void> _invite(BuildContext row) async {
    final box = row.findRenderObject() as RenderBox?;
    final l10n = AppLocalizations.of(context);
    final session = await SessionStore.instance.loadSession();
    if (session == null) return;
    await SharePlus.instance.share(ShareParams(
      text: l10n.contactsInviteMessage(kInviteSiteUrl, session.username),
      // An iPad needs somewhere to point the popover.
      sharePositionOrigin:
          box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IosPage(
      title: l10n.contactsTitle,
      actions: [
        if (_sync.syncing || _busy)
          CupertinoActivityIndicator(
            radius: 9,
            color: ThemeScope.of(context).inkMuted,
          ),
      ],
      slivers: _refused || _sync.denied
          ? _denied(l10n)
          : _sync.on
              ? _list(l10n)
              : _intro(l10n),
    );
  }

  List<Widget> _intro(AppLocalizations l10n) => readableSlivers(context, [
        const SizedBox(height: 24),
        EmptyState(
          icon: CupertinoIcons.book_fill,
          title: l10n.contactsIntroTitle,
          message: l10n.contactsIntroBody,
          actionLabel: l10n.contactsTurnOn,
          onAction: _busy ? null : _turnOn,
        ),
      ]);

  List<Widget> _denied(AppLocalizations l10n) => readableSlivers(context, [
        const SizedBox(height: 24),
        EmptyState(
          icon: CupertinoIcons.lock_fill,
          title: l10n.contactsDeniedTitle,
          message: l10n.contactsDeniedBody,
          actionLabel: l10n.contactsOpenSettings,
          onAction: () => const DeviceContacts().openSettings(),
        ),
        if (_sync.on) ...[const SizedBox(height: 32), _offRow(l10n)],
      ]);

  Widget _offRow(AppLocalizations l10n) => GroupedSection(
        footer: l10n.contactsTurnOffFooter,
        children: [
          GroupedRow(
            title: l10n.contactsTurnOff,
            destructive: true,
            chevron: false,
            onTap: _busy ? null : _turnOff,
          ),
        ],
      );

  List<Widget> _list(AppLocalizations l10n) {
    final theme = ThemeScope.of(context);
    final matches = _sync.searchMatches(_query);
    final others = _sync.searchOthers(_query);
    final searching = _query.trim().isNotEmpty;
    final nothing = searching && matches.isEmpty && others.isEmpty;
    final side = readableInset(context);
    return [
      SliverPadding(
        padding: side,
        sliver: SliverList.list(children: [
          SearchField(
            controller: _q,
            hintText: l10n.contactsSearchHint,
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 18),
          if (!_sync.findable && !searching) ...[
            SoftNote(
              icon: CupertinoIcons.info_circle_fill,
              text: l10n.contactsNotFindable,
            ),
            const SizedBox(height: 24),
          ],
          if (nothing) DiscoverEmptyLine(l10n.discoverListsNoMatches(_query)),
          if (matches.isNotEmpty || !searching)
            PageSectionHeader(
              l10n.contactsOnMonkeyHub,
              count: '${matches.length}',
            ),
          if (matches.isEmpty && !searching)
            DiscoverEmptyLine(l10n.contactsNoneYet),
          for (final m in matches)
            PersonResultRow(
              key: ValueKey(m.user.id),
              user: relatedUser(widget.repo, m.user),
              contactName: m.contactName,
              repo: widget.repo,
              api: widget.api,
              onChanged: _onChange,
            ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 24),
            PageSectionHeader(
              l10n.contactsInviteSection,
              count: '${others.length}',
            ),
          ],
        ]),
      ),
      // Built as it scrolls: an address book runs to thousands.
      if (others.isNotEmpty)
        SliverPadding(
          padding: side,
          sliver: DecoratedSliver(
            decoration: discoverCardDecoration(theme),
            sliver: SliverList.builder(
              itemCount: others.length,
              itemBuilder: (_, i) => _inviteRow(theme, l10n, others[i]),
            ),
          ),
        ),
      SliverPadding(
        padding: readableInset(
          context,
          top: 32,
          bottom: 40 + MediaQuery.paddingOf(context).bottom,
        ),
        sliver: SliverToBoxAdapter(
          child: searching ? const SizedBox.shrink() : _offRow(l10n),
        ),
      ),
    ];
  }

  Widget _inviteRow(AppTheme theme, AppLocalizations l10n, DeviceContact c) =>
      PersonRow(
        key: ValueKey('contact_${c.id}'),
        // Initials: the address book's own photo is not read.
        avatar: UserAvatar(
          user: ChatUser(id: 'contact_${c.id}', username: c.name, name: c.name),
          size: 40,
          showStatus: false,
        ),
        title: c.name,
        subtitle: c.emails.firstOrNull,
        trailing: Builder(
          builder: (row) => RowPillButton(
            label: l10n.contactsInvite,
            semanticLabel: '${l10n.contactsInvite}, ${c.name}',
            onTap: () => _invite(row),
          ),
        ),
      );
}
