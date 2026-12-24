import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'dart:async';
import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import '../backend/chat_api.dart';
import '../contacts/contact_sync.dart';
import '../contacts/related_user.dart';
import '../data/chat_repository.dart';
import '../models/chat_room.dart';
import '../models/chat_user.dart';
import '../family/family_service.dart';
import '../theme/layout.dart';
import '../theme/theme_scope.dart';
import '../widgets/adaptive_page_body.dart';
import '../widgets/discover_rows.dart';
import '../widgets/person_result_row.dart';
import '../widgets/search_field.dart';
import 'navigation/enter_public_room.dart';


/// Which half of search this screen is.
///
/// Fixed for the life of the screen. Discover reaches each half through its own
/// door, so an in-place PEOPLE/ROOMS switcher here would re-mix the two worlds
/// that the doors exist to keep apart.
enum SearchMode { people, rooms }

/// Ties this screen's search bar to the Discover door that opens it.
///
/// One tag per mode, because both doors are on Discover at the same time and a
/// tag shared between them would make each one a candidate destination for the
/// other's flight.
String searchFieldHeroTagFor(SearchMode mode) => 'search-door-${mode.name}';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.repo,
    required this.api,
    required this.mode,
    this.heroTag,
    this.family,
  });
  final ChatRepository repo;
  final ChatApi api;
  final SearchMode mode;

  /// Tag of the door this screen flies out of, when there is one — normally
  /// [searchFieldHeroTagFor] of [mode].
  ///
  /// Null falls back to the route's own fade-and-slide, which is what every
  /// entry point that has no single box to fly from wants: Discover's SEE ALL
  /// row opens the same screen from somewhere that isn't a search door.
  final String? heroTag;

  /// Optional so existing callers keep working; falls back to
  /// [FamilyService.maybeInstance]. Threaded through so the room results can
  /// run the same child approval gate Discover does.
  final FamilyService? family;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  String _query = '';
  Timer? _debounce;

  bool get _people => widget.mode == SearchMode.people;

  FamilyService? get _family => widget.family ?? FamilyService.maybeInstance;

  /// Rooms this child has already asked about in this session, so a second tap
  /// doesn't file a duplicate approval into their guardian's queue.
  Set<String> _awaiting = {};

  List<ChatUser> _users = [];
  List<ChatRoom> _rooms = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    // Without this, `repo.isJoined` is sampled once at build, so a room joined
    // from here (or on another device) keeps rendering as un-joined.
    widget.repo.addListener(_onRepoChange);
    if (_people) {
      ContactSync.instance.addListener(_onRepoChange);
      unawaited(ContactSync.instance.open(widget.repo.userId, widget.api));
    }
    _refresh();
  }

  @override
  void dispose() {
    widget.repo.removeListener(_onRepoChange);
    ContactSync.instance.removeListener(_onRepoChange);
    _q.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  List<ContactMatch> get _contactMatches => _query.trim().isEmpty
      ? const []
      : ContactSync.instance.searchMatches(_query);

  void _onRepoChange() {
    if (mounted) setState(() {});
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    final hasQuery = v.isNotEmpty;
    setState(() {
      _query = v;
      _loading = hasQuery;
      if (!hasQuery) _users = const [];
    });
    if (hasQuery) {
      _debounce = Timer(const Duration(milliseconds: 250), _refresh);
    } else if (!_people) {
      _refresh();
    }
  }

  /// Re-runs the current query.
  ///
  /// [silent] keeps the existing results on screen while the new ones are in
  /// flight. Every refresh that happens because the user came BACK from
  /// somewhere uses it: flipping `_loading` there would tear the whole list
  /// down to a spinner and rebuild it, which on a returning transition reads
  /// as the screen having lost its place.
  Future<void> _refresh({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final me = widget.repo.userId ?? '';
    try {
      if (_people) {
        _users = _query.isEmpty
            ? const []
            : await widget.api.searchUsers(query: _query, currentUserId: me);
      } else {
        // Pass the viewer — the backend blanks this list for any child account
        // (rooms.ts listPublic). Omitting it here would route around the very
        // gate Discover relies on.
        final rs = await widget.api.listPublic(
          viewerUserId: widget.repo.userId,
        );
        _rooms = _query.isEmpty
            ? rs
            : rs
                  .where(
                    (r) => r.name.toLowerCase().contains(_query.toLowerCase()),
                  )
                  .toList();
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Re-reads the results without a spinner, for a return from a pushed route.
  ///
  /// Rooms don't need it — a join already lands through `repo.addListener` —
  /// so it is a no-op there rather than a pointless `listPublic` round trip.
  void _refreshPeopleQuietly() {
    if (!_people || _query.isEmpty) return;
    _refresh(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          theme.backgroundLayer(context),
          // See home_screen: the bottom inset leaves a dead strip of
          // background under the scroller, which reads as a solid bar. The
          // list clears the home indicator with its own padding instead.
          SafeArea(
            bottom: false,
            child: AdaptivePageBody(
              child: Column(
                children: [
                  _Header(
                    q: _q,
                    heroTag: widget.heroTag,
                    hintText: _people
                        ? AppLocalizations.of(context).searchScreenHintPeople
                        : AppLocalizations.of(context).searchScreenHintRooms,
                    onChanged: _onChanged,
                    onClose: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: _ResultsReveal(
                      child: AnimatedSwitcher(
                        duration: theme.motionMed,
                        switchInCurve: theme.motionEntrance,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position:
                                Tween(
                                      begin: const Offset(0, 0.06),
                                      end: Offset.zero,
                                    )
                                    .chain(
                                      CurveTween(curve: theme.motionEntrance),
                                    )
                                    .animate(anim),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (currentChild, previousChildren) => Stack(
                          alignment: Alignment.topCenter,
                          children: [...previousChildren, ?currentChild],
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(widget.mode),
                          child: _loading && !(_people && _contactMatches.isNotEmpty)
                              ? Center(
                                  child: CupertinoActivityIndicator(color: theme.inkMuted),
                                )
                              : (_people ? _peopleBody() : _roomsBody()),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _peopleBody() {
    final theme = ThemeScope.of(context);
    // A child only matches people they already have as they type; anyone else
    // needs the complete username. Say so up front and again when nothing
    // matched, otherwise the rule reads as the search being broken.
    final isChild = FamilyService.maybeInstance?.isChild == true;
    if (_query.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Center(
          child: Text(
            isChild
                ? AppLocalizations.of(context).searchScreenPeoplePromptChild
                : AppLocalizations.of(
                    context,
                  ).searchScreenPeoplePromptDefault,
            style: theme.bodySoft,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    // Contacts answer from memory, so they are up before the server has
    // replied, and a contact name nobody else can search for finds its owner.
    final known = _contactMatches;
    final knownIds = {for (final m in known) m.user.id};
    final rows = [
      for (final m in known) relatedUser(widget.repo, m.user),
      for (final u in _users)
        if (!knownIds.contains(u.id)) u,
    ];
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Center(
          child: Text(
            isChild
                ? AppLocalizations.of(context).searchScreenNoMatchChild
                : AppLocalizations.of(context).searchScreenNoMatchDefault,
            style: theme.bodySoft,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(20, 0, 20, edgeToEdgeBottom(context)),
      itemCount: rows.length,
      itemBuilder: (_, i) => PersonResultRow(
        // Keyed by identity, not by position. These rows carry their own
        // `_busy` state and the list is rebuilt under them by every refresh;
        // without this, a re-ordered result set hands one person's row the
        // state of whoever used to sit at that index.
        key: ValueKey(rows[i].id),
        user: rows[i],
        contactName: ContactSync.instance.nameFor(rows[i].id),
        repo: widget.repo,
        api: widget.api,
        onChanged: _refreshPeopleQuietly,
      ),
    );
  }

  Widget _roomsBody() {
    final theme = ThemeScope.of(context);
    if (_rooms.isEmpty) {
      final msg = _query.isEmpty
          ? AppLocalizations.of(context).searchScreenNoRoomsYet
          : AppLocalizations.of(context).searchScreenNoRoomsMatch;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Center(child: Text(msg, style: theme.bodySoft)),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(20, 0, 20, edgeToEdgeBottom(context)),
      itemCount: _rooms.length,
      itemBuilder: (_, i) => _RoomRow(
        room: _rooms[i],
        repo: widget.repo,
        api: widget.api,
        family: _family,
        awaiting: _awaiting.contains(_rooms[i].id),
        onAsked: (id) {
          if (mounted) setState(() => _awaiting = {..._awaiting, id});
        },
      ),
    );
  }
}

/// Holds the results back until the bar has nearly landed, and takes them
/// away first on the way out.
///
/// The route fades in as a whole, but the bar flies in from Discover's door:
/// with the results riding the route's fade, the list was already sitting at
/// the top of the screen while the bar was still crossing it — over the old
/// page showing through, and under the flying bar. Late in, early out, the
/// bar flies over an empty page at both ends of the trip.
class _ResultsReveal extends StatelessWidget {
  const _ResultsReveal({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context)?.animation;
    if (route == null) return child;
    // The same interval both ways: reversing, it reaches 0 at 0.5, so the
    // list is gone by the time the bar is halfway home. The rise lives here
    // rather than on the route, whose bar must hold still for its flight.
    final reveal = route.drive(
      CurveTween(curve: const Interval(0.5, 1, curve: Curves.easeOutCubic)),
    );
    return FadeTransition(
      opacity: reveal,
      child: SlideTransition(
        position: reveal.drive(
          Tween(begin: const Offset(0, 0.03), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.q,
    required this.heroTag,
    required this.hintText,
    required this.onChanged,
    required this.onClose,
  });
  final TextEditingController q;
  final String? heroTag;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      // The shared bar, and the far end of the flight out of Discover's
      // door — both halves of Explore land here, so both get the same clear
      // button and the same shape. Its own Cancel, not one drawn beside it:
      // the field slides it in once it has focus (on landing, so it arrives
      // after the pill has touched down), and Cancel here leaves the screen.
      child: SearchField(
        controller: q,
        hintText: hintText,
        onChanged: onChanged,
        autofocus: true,
        heroTag: heroTag,
        showCancel: true,
        onCancel: onClose,
      ),
    );
  }
}

/// The full public-room list — this screen with an empty query — and Discover's
/// preview of it are the same rows, so they're the same widget. They were two
/// near-copies that had already drifted (this one printed the description in
/// `monoTiny`, showed no ephemeral pill, and had no member-count unit), and a
/// redesign of one would have left the other squashed.
class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.room,
    required this.repo,
    required this.api,
    required this.family,
    required this.awaiting,
    required this.onAsked,
  });
  final ChatRoom room;
  final ChatRepository repo;
  final ChatApi api;
  final FamilyService? family;

  /// This child has already raised this room with a grown-up.
  final bool awaiting;
  final ValueChanged<String> onAsked;

  @override
  Widget build(BuildContext context) {
    return PublicRoomTile(
      room: room,
      api: api,
      awaiting: awaiting,
      // Same rule Discover tiles use.
      joined: repo.isJoined(room),
      // Goes through the shared flow rather than straight to the join sheet.
      // This row used to skip the child approval gate entirely: the server
      // still refused the join, but no approval was ever filed, so a child got
      // "couldn't join — try again" with no way to ask anyone.
      onTap: () => enterPublicRoom(
        context,
        room: room,
        repo: repo,
        api: api,
        family: family,
        alreadyAsked: awaiting,
        onAsked: onAsked,
      ),
    );
  }
}
