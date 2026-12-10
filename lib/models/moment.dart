/// One thing that happened today.
///
/// A moment is media + words + who + when. Whether it also *scores* is one
/// optional field, [tag]. Untagged, it is a highlight — a good sunset, a stray
/// cat, anything worth showing. Tagged, it additionally lands on the standings
/// board.
///
/// The collapse is deliberate: the standings board reads rows the composer
/// already writes, so it needs no write path of its own, and tagging a photo
/// you just took is one tap rather than a second feature.
library;

import 'package:flutter/widgets.dart' show BuildContext;

import '../data/profile_scope.dart';

import '../games/ranking.dart';
import '../services/link_preview_service.dart' show LinkPreview;

/// The scoring categories.
///
/// Wire values are mirrored in `backend/convex/feed.ts`'s `TAGS`. There is no
/// shared constants mechanism between Dart and TypeScript in this repo — error
/// codes are duplicated as literals on both sides too — so a change here is a
/// change in both files, and [MomentTag.parse] must keep failing soft.
enum MomentTag {
  /// The improbable coincidence. You ran into your dentist in Lisbon. What are
  /// the odds — no benefit implied, just the universe being strange.
  fate('fate'),

  /// You did a reasonable thing and the timing made it pointless. Washed the
  /// car; it rained at four. The English for "kerizlik" — the universe mocking
  /// your effort, self-inflicted rather than merely unlucky.
  jinx('jinx'),

  /// It went your way. Caught the train with two seconds to spare, found
  /// parking directly outside. The mirror of [jinx].
  luck('luck'),

  /// You said it would happen, everyone doubted you, it happened.
  calledIt('calledIt'),

  /// Brain fully off. Walked into a room and forgot why, said "you too" to the
  /// waiter, put the cereal in the fridge.
  npc('npc');

  const MomentTag(this.wire);

  /// The string stored on the backend. Kept explicit rather than using `.name`
  /// so renaming a Dart member can never silently orphan every stored row.
  final String wire;

  static final Map<String, MomentTag> _byWire = {
    for (final t in values) t.wire: t,
  };

  /// Resolves a stored tag. Returns null for absent AND for unknown, so a tag
  /// added by a newer client renders as a plain highlight on an older one
  /// rather than crashing it.
  static MomentTag? parse(String? s) => s == null ? null : _byWire[s];
}

/// What kind of media a moment carries, if any.
enum MomentMedia {
  none,
  image,
  video;

  static MomentMedia parse(String? s) => switch (s) {
    'image' => MomentMedia.image,
    'video' => MomentMedia.video,
    _ => MomentMedia.none,
  };
}

/// One person's reaction to a moment, with the name already attached — the
/// board never resolves a `users` document (see `feed.ts`'s `momentView`), so
/// the name has to already be riding on the row it's read from.
class MomentReactor {
  const MomentReactor({
    required this.emoji,
    required this.userId,
    required this.name,
    this.username,
    this.avatarStorageId,
    this.createdAt,
  });

  final String emoji;
  final String userId;
  final String name;

  /// The reactor's handle, for the "who reacted" sheet. Null on reactions
  /// from before it was recorded.
  final String? username;

  /// Their face, when this viewer may see it (the server applies the
  /// reactor's avatar setting).
  final String? avatarStorageId;

  /// When they reacted; the avatar row puts the latest first.
  final DateTime? createdAt;

  static MomentReactor fromJson(Map r) => MomentReactor(
        emoji: r['emoji']?.toString() ?? '',
        userId: r['userId']?.toString() ?? '',
        name: r['name']?.toString() ?? '',
        username: r['username']?.toString(),
        avatarStorageId: r['avatarStorageId']?.toString(),
        createdAt: r['createdAt'] is num
            ? DateTime.fromMillisecondsSinceEpoch((r['createdAt'] as num).toInt())
            : null,
      );
}

class Moment {
  const Moment({
    required this.id,
    required this.userId,
    required this.dayKey,
    required this.createdAt,
    required this.expiresAt,
    required this.authorName,
    required this.authorUsername,
    required this.mine,
    required this.seen,
    this.tag,
    this.caption,
    this.mediaStorageId,
    this.posterStorageId,
    this.mediaKind = MomentMedia.none,
    this.authorAvatarStorageId,
    this.reactionCounts = const {},
    this.myReactions = const {},
    this.reactors = const [],
    this.commentCount = 0,
    this.link,
  });

  final String id;
  final String userId;

  /// `YYYY-MM-DD` in the AUTHOR's local zone — not the viewer's. Two friends in
  /// different timezones legitimately disagree about which day a moment
  /// belongs to, and the author's answer is the one that means something.
  final String dayKey;

  final DateTime createdAt;

  /// When this drops off friends' boards. The row and the blob both survive in
  /// the author's archive, so this is a listing rule and not a deletion
  /// deadline — see the note in `backend/convex/schema.ts`.
  final DateTime expiresAt;

  final String authorName;
  final String authorUsername;
  final String? authorAvatarStorageId;

  /// The author's live name from the profile cache, [authorName] (the copy
  /// stored on the row) as fallback. A deleted account reads "Deleted account".
  String nameIn(BuildContext context) =>
      context.profileName(userId, fallback: authorName);

  /// The author's live handle, [authorUsername] as fallback.
  String usernameIn(BuildContext context) =>
      context.profileUsername(userId, fallback: authorUsername);

  /// The author's face as this viewer may see it; the copy only when no
  /// profile is known.
  String? avatarIn(BuildContext context) =>
      context.profileAvatar(userId, fallback: authorAvatarStorageId);

  /// Whether the viewer wrote this.
  final bool mine;

  /// Whether the viewer has already opened it. Always true for your own.
  final bool seen;

  /// Null for a plain highlight.
  final MomentTag? tag;

  final String? caption;
  final String? mediaStorageId;
  final String? posterStorageId;
  final MomentMedia mediaKind;

  /// A link the author attached (a Reddit thread, an article), with the
  /// preview their device built when posting. Viewers never fetch the page.
  final LinkPreview? link;

  /// The link preview's picture: the row's poster on a photo or words-only
  /// moment. A video's poster is its frame, so a video's link has none.
  String? get linkImageStorageId =>
      link == null || mediaKind == MomentMedia.video ? null : posterStorageId;

  /// emoji → how many people reacted with it.
  final Map<String, int> reactionCounts;

  /// The emoji the viewer themselves added, for the filled/unfilled state.
  final Set<String> myReactions;

  /// Who's behind each count in [reactionCounts]. Sparser than the counts:
  /// reactions from before names were denormalized onto the row are dropped
  /// rather than shown with a blank name, so this can undercount briefly.
  final List<MomentReactor> reactors;

  /// How many comments and replies it has. A stored counter on the server
  /// (`moments.commentCount`), so the board can show it without reading the
  /// conversation.
  final int commentCount;

  /// The picture to show for this moment, or null when there is none to show.
  ///
  /// A video's poster frame stands in for it. Poster extraction is mobile-only
  /// (`video_thumbnail` wraps MediaMetadataRetriever / AVAssetImageGenerator and
  /// has no web or desktop implementation), so a video composed on the web has
  /// no poster and correctly reports none here.
  ///
  /// One getter because every surface that renders a moment has to agree with
  /// every other one about whether there is a picture at all — the rail, the
  /// archive grid and the viewer each decide what to draw from it, and the feed
  /// decides from it whether a Hero flight has anything to fly.
  String? get thumbStorageId =>
      mediaKind == MomentMedia.video ? posterStorageId : mediaStorageId;

  /// Whether this moment opens full screen: anything with a picture, and any
  /// video, poster or not.
  ///
  /// Not the same as [thumbStorageId] != null. A video posted before the web
  /// grew a poster of its own (or from a desktop, which still has none) has no
  /// picture, and gating the full-screen viewer on one opened it as a words-
  /// only card with no way to play it at all.
  bool get opensFullScreen =>
      thumbStorageId != null ||
      (mediaKind == MomentMedia.video && mediaStorageId != null);

  /// Whether this still counts toward friends' boards at [now].
  ///
  /// Takes the instant rather than reading the clock so the expiry sweep and
  /// the widget tests agree on what "now" is.
  bool isLive(DateTime now) => now.isBefore(expiresAt);

  /// How far through its visible life this is, 0 (fresh) → 1 (expired).
  ///
  /// The exact argument `AppTheme.ephemeralSignature` takes. Clamped, because
  /// a moment can outlive its window on your own board.
  double decayProgress(DateTime now) {
    final total = expiresAt.difference(createdAt).inMilliseconds;
    if (total <= 0) return 1;
    final gone = now.difference(createdAt).inMilliseconds;
    return (gone / total).clamp(0.0, 1.0);
  }

  static Moment fromJson(Map<String, dynamic> j) {
    // The wire shape is a LIST of `{emoji, count}`, not a map keyed by the
    // emoji — Convex field names must be non-control ASCII, so an emoji-keyed
    // object serializes fine right up until it doesn't and takes the whole
    // query with it. Flattened into a map here because that is what every
    // consumer wants; the wire is the only place the shape matters.
    //
    // Pattern-matched rather than cast: a hard `as List` here would turn any
    // future wire drift into a thrown parse for EVERY moment in the payload,
    // which is the same "whole board goes blank" failure by another route.
    final counts = <String, int>{};
    final rawCounts = j['reactionCounts'];
    if (rawCounts is List) {
      for (final e in rawCounts) {
        if (e is! Map) continue;
        final emoji = e['emoji']?.toString();
        final n = (e['count'] as num?)?.toInt() ?? 0;
        if (emoji != null && emoji.isNotEmpty && n > 0) counts[emoji] = n;
      }
    }
    final link = LinkPreview.fromJson(j['link']);
    var caption = j['caption']?.toString();
    // The server ships a link-only moment's url as its caption for builds that
    // predate `link`; here the card says it, so the words would repeat it.
    if (link != null && caption?.trim() == link.url) caption = null;
    return Moment(
      id: j['_id'].toString(),
      userId: j['userId'].toString(),
      dayKey: j['dayKey']?.toString() ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (j['createdAt'] as num?)?.toInt() ?? 0,
      ),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (j['expiresAt'] as num?)?.toInt() ?? 0,
      ),
      authorName: j['authorName']?.toString() ?? '',
      authorUsername: j['authorUsername']?.toString() ?? '',
      // Never `.toString()` a possibly-null id: `null.toString()` is the
      // four-character string "null", which then gets treated as a real
      // storage id downstream. That exact bug is documented on
      // `ChatApi.getFileUrl` and it poisoned a cache for the length of an
      // install.
      authorAvatarStorageId: j['authorAvatarStorageId']?.toString(),
      mine: j['mine'] == true,
      seen: j['seen'] == true,
      tag: MomentTag.parse(j['tag']?.toString()),
      caption: caption,
      link: link,
      mediaStorageId: j['mediaStorageId']?.toString(),
      posterStorageId: j['posterStorageId']?.toString(),
      mediaKind: MomentMedia.parse(j['mediaKind']?.toString()),
      reactionCounts: counts,
      myReactions: {
        for (final e in (j['myReactions'] as List?) ?? const []) e.toString(),
      },
      commentCount: (j['commentCount'] as num?)?.toInt() ?? 0,
      reactors: [
        for (final r in (j['reactors'] as List?) ?? const [])
          if (r is Map) MomentReactor.fromJson(r),
      ],
    );
  }
}

/// Per-tag totals for one person on one day.
///
/// Derived on the client from the board payload rather than fetched: the rows
/// are already there, and a second query for a sum would be a second
/// subscription on a screen that is deliberately limited to one.
class MomentTally {
  const MomentTally({
    required this.userId,
    required this.counts,
    this.name = '',
  });

  final String userId;

  /// The author's display name off their newest moment; equal totals are
  /// listed A to Z by it.
  final String name;
  final Map<MomentTag, int> counts;

  int get total => counts.values.fold(0, (a, b) => a + b);

  int of(MomentTag t) => counts[t] ?? 0;

  /// Groups [moments] into one tally per author, tagged rows only.
  ///
  /// Pure, and deliberately free of any Flutter binding, so the standings
  /// arithmetic can be unit-tested without pumping a widget — the discipline
  /// `RadialGeometry` and `pending_reconcile.dart` already follow here.
  static List<MomentTally> from(Iterable<Moment> moments) {
    final byUser = <String, Map<MomentTag, int>>{};
    final names = <String, String>{};
    for (final m in moments) {
      final tag = m.tag;
      if (tag == null) continue;
      names.putIfAbsent(m.userId, () => m.authorName);
      final counts = byUser.putIfAbsent(m.userId, () => <MomentTag, int>{});
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
    final out = [
      for (final e in byUser.entries)
        MomentTally(userId: e.key, counts: e.value, name: names[e.key] ?? ''),
    ];
    // Highest total first; equal totals share a place (see [placesOf]) and
    // are listed A to Z, with the id last only so identical names hold still.
    out.sort((a, b) {
      final c = b.total.compareTo(a.total);
      if (c != 0) return c;
      final byName = compareNames(a.name, b.name);
      return byName != 0 ? byName : a.userId.compareTo(b.userId);
    });
    return out;
  }

  /// The 1-based place of each of [tallies] (in their order), equal totals
  /// sharing one: "1, 1, 2". A tie is a tie, and ranking one of two equal
  /// scores higher would be inventing an order the board does not have.
  static List<int> placesOf(List<MomentTally> tallies) =>
      rankedPlaces(tallies, (a, b) => a.total == b.total);
}
