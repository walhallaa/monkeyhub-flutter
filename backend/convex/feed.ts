import { mutation, query } from "./functions";
import { internal } from "./_generated/api";
import { v } from "convex/values";
import type { Id } from "./_generated/dataModel";

import { ACCOUNT_CHILD, assertChildPolicy } from "./childGuard";
import { hasHit } from "./contentFilter";
import { screenAndReport } from "./moderationCore";
import { attachFile, claimUpload } from "./files";
import {
  MAX_EXTRA_GUESSES,
  MAX_GUESSES,
  SLOTS,
  answerFor,
  limitOf,
  pegsForSlots,
  score,
} from "./puzzle";
import { getLiveUser } from "./deletionCore";
import { deleteMomentCore } from "./momentCleanup";
import { lensFor } from "./visibility";
import { profileOf, userLikeOfProfile } from "./profileView";
import { byNameThenId, competitionPlaces } from "./ranking";
import { LINK_PREVIEW_CAPS } from "./messages";

/**
 * The Feed board — "TODAY".
 *
 * Everything here is scoped to one local calendar day. A moment is visible to
 * friends for 24 hours and then drops off their boards; the row and its blob
 * survive forever in the author's own archive.
 *
 * ## The tag collapse
 *
 * A highlight and a point are the same row. `tag` absent = a highlight; `tag`
 * set = it also scores on the standings board. Everything below therefore
 * serves both features, and the standings board needs no writer of its own.
 *
 * ## Two rules this file must never break
 *
 * 1. **`board` is subscribed, so it must not read a `users` document.** Doing
 *    so joins the invalidation set of every presence heartbeat (one per friend
 *    per 90s) and the board re-renders forever. Author name and avatar are
 *    denormalized onto the moment at write time for exactly this reason.
 * 2. **Identity is the `userId` argument.** There is no `ctx.auth` anywhere in
 *    this deployment. Every function re-derives permission from the argument,
 *    and nothing returns a field the caller could not already see.
 */

/** How long a moment stays on friends' boards. */
const VISIBLE_MS = 24 * 60 * 60 * 1000;

/** The tags a moment may carry. Mirrored in lib/models/moment.dart. */
const TAGS = new Set(["fate", "jinx", "luck", "calledIt", "npc"]);

/**
 * Per-day, per-tag cap on self-awarded points.
 *
 * Five, not twenty. Points are self-reported and unverifiable — that is the
 * joke, and it works between friends — but the cap is what keeps a number
 * meaning something. Twenty was high enough that nobody would ever hit it,
 * which makes it not a cap at all; five is low enough that the fifth JINX of
 * the day is a real decision about whether it earned the slot.
 *
 * Enforced server-side because a client-side cap is a suggestion. Untagged
 * highlights are NOT capped: there is no scoreboard to distort, and rate
 * limiting someone's photos would be hostile.
 */
const MAX_TAGGED_PER_DAY = 5;

/**
 * How many different emoji one person may leave on one moment — and, in
 * momentComments.ts, on one comment under it. Mirrored as
 * `kMaxMomentReactionsPerPerson` in lib/models/reaction_limits.dart, which
 * exists only so the client can explain the cap before sending; this is the
 * one that holds.
 *
 * Per person rather than per moment: what is being prevented is one friend
 * spraying the picker across a photo, not a popular photo collecting a crowd.
 */
export const MAX_MOMENT_REACTIONS_PER_PERSON = 5;

/** Longest caption we will store. Matches the composer's own counter. */
const MAX_CAPTION = 280;

/**
 * The stored form of a highlight's link, or undefined when it may not be
 * kept: an http(s) url within the message caps, every string trimmed and
 * clipped to them. Built ONCE by the author's device, like a message's link
 * preview, so no viewer ever fetches the linked page and hands it their IP.
 * The picture rides as the row's `posterStorageId` (see `moments.link`).
 */
export function cleanMomentLink(
  link:
    | { url: string; title?: string; description?: string; siteName?: string }
    | undefined
) {
  if (!link) return undefined;
  const url = link.url.trim();
  if (url.length === 0 || url.length > LINK_PREVIEW_CAPS.url) return undefined;
  if (!/^https?:\/\/[^\s]+$/i.test(url)) return undefined;
  const clip = (s: string | undefined, n: number) => {
    const t = s?.trim();
    return t ? t.slice(0, n) : undefined;
  };
  const title = clip(link.title, LINK_PREVIEW_CAPS.title);
  const description = clip(link.description, LINK_PREVIEW_CAPS.description);
  const siteName = clip(link.siteName, LINK_PREVIEW_CAPS.siteName);
  return {
    url,
    ...(title !== undefined ? { title } : {}),
    ...(description !== undefined ? { description } : {}),
    ...(siteName !== undefined ? { siteName } : {}),
  };
}

/**
 * How many friends the board will fan out over.
 *
 * The board issues one indexed read per friend. That is fine at this app's
 * scale (a private friends app; friend counts are tens) and far cheaper than a
 * global scan, but it must not be unbounded — a subscribed query that grows
 * without limit is how a small box falls over. Beyond this the board shows the
 * most recently added friends; nothing breaks, it just stops growing.
 */
export const MAX_FANOUT = 200;

/**
 * A moment as any viewer may see it.
 *
 * Hand-built rather than spread, following friends.ts: the literal shape of
 * this object IS the access-control boundary, and a `...moment` would ship
 * whatever field someone adds to the table next.
 */
function momentView(
  m: any,
  opts: {
    reactions: any[];
    seen: boolean;
    mine: boolean;
    viewerId: any;
    /**
     * The author's live name and handle (see [identityOfRow] and
     * [identityOfProfile]), so a rename shows and a moment written without
     * copies still has a name.
     */
    author?: Identity;
    /**
     * Each reactor, resolved by [reactorLens] before this runs. Their face and
     * name follow the reactor's LIVE settings (`lens.canSee` on the users
     * row), not a copy frozen onto the reaction when they reacted, so a
     * reactor who has since gone private stops showing on the board.
     */
    reactors: ReactorLens;
  }
) {
  // An ARRAY of {emoji, count}, never an object keyed by the emoji.
  //
  // Convex field names must be non-control ASCII, so `counts["❤️"] = 1` builds
  // fine, survives the whole handler, and then throws in `convexToJson` on the
  // way out — taking the entire board with it. One reaction anywhere in the
  // payload emptied highlights, points, activity and the puzzle at once, and
  // because the failure is in serialization rather than the query, nothing in
  // the handler could catch it.
  //
  // Emoji as a VALUE is legal; only as a KEY is it rejected. This is also the
  // house pattern already — see messages.ts, which ships raw `reactions` rows
  // as an array and has never hit this.
  const tally = new Map<string, number>();
  for (const r of opts.reactions) {
    // Same blocked-either-way rule as `reactors` below, so a count never
    // says more people reacted than there are faces to show.
    if (opts.reactors.hidden(r.userId)) continue;
    tally.set(r.emoji, (tally.get(r.emoji) ?? 0) + 1);
  }
  const counts = Array.from(tally, ([emoji, count]) => ({ emoji, count }));
  return {
    _id: m._id,
    userId: m.userId,
    dayKey: m.dayKey,
    tag: m.tag,
    // A link-only highlight has no caption of its own. Builds from before
    // `link` existed never read that field, so they get the url as the
    // caption (they linkify it) rather than an empty card; current builds
    // drop a caption that is exactly the link's url.
    caption: m.caption ?? m.link?.url,
    link: m.link,
    mediaStorageId: m.mediaStorageId,
    posterStorageId: m.posterStorageId,
    mediaKind: m.mediaKind,
    createdAt: m.createdAt,
    expiresAt: m.expiresAt,
    authorName: opts.author ? opts.author.name : "",
    authorUsername: opts.author ? opts.author.username : "",
    reactionCounts: counts,
    // A stored counter, not a count — see `moments.commentCount`.
    commentCount: m.commentCount ?? 0,
    // Who's behind each count. A flat array of (emoji, name) pairs, not an
    // object keyed by emoji — same reason `reactionCounts` is an array above.
    // A reactor whose account is gone drops out.
    reactors: opts.reactions
      .filter(
        (r: any) =>
          !opts.reactors.hidden(r.userId) && opts.reactors.user(r.userId)
      )
      .map((r: any) => {
        const person = opts.reactors.user(r.userId);
        return {
          emoji: r.emoji,
          userId: r.userId,
          // A row being deleted is an empty name, never its internal handle.
          name: person ? identityOfRow(person).name : "",
          username: person ? identityOfRow(person).username : "",
          avatarStorageId:
            person && opts.reactors.lens.canSee(person, "avatar")
              ? person.avatarStorageId
              : undefined,
          createdAt: r.createdAt,
        };
      }),
    // Resolved here rather than patched onto the result by each caller. Both
    // call sites used to do that themselves, which is one caller away from a
    // surface that silently reports nobody's own reactions.
    myReactions: opts.reactions
      .filter((r: any) => r.userId === opts.viewerId)
      .map((r: any) => r.emoji),
    seen: opts.seen,
    mine: opts.mine,
  };
}

/** What a moment shows for its author: a live name and handle. */
type Identity = { name: string; username: string };

/**
 * From a `users` row the caller already holds. A row being deleted gives
 * empty strings (the client says "Deleted account"), never its internal handle.
 */
function identityOfRow(row: any): Identity {
  if (!row || row.deletingAt !== undefined) return { name: "", username: "" };
  return { name: row.name ?? row.username ?? "", username: row.username ?? "" };
}

/**
 * From the `profiles` point read, so a subscribed query does not follow the
 * `users` row (which presence and profile edits write). Falls back to the
 * `users` row only until the backfill has made the profile.
 */
async function identityOfProfile(ctx: any, userId: any): Promise<Identity> {
  const p = await ctx.db
    .query("profiles")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .first();
  if (p) {
    return p.deleted
      ? { name: "", username: "" }
      : { name: p.name, username: p.username };
  }
  return identityOfRow(await ctx.db.get(userId));
}

/** Most reactions one moment contributes to the board payload. */
export const BOARD_REACTIONS_CAP = 300;

/** What [momentView] needs to shape reactors; see [reactorLens]. */
type ReactorLens = {
  lens: Awaited<ReturnType<typeof lensFor>>;
  /** Blocked in either direction: the reaction is dropped. */
  hidden: (id: any) => boolean;
  user: (id: any) => any;
  /** Loads every reactor of [reactions] not already known, in parallel. */
  prepare: (reactions: any[]) => Promise<void>;
};

/**
 * Resolves reactors' LIVE rows for a board read.
 *
 * The reactor's photo setting is read live, so changing it takes effect on the
 * board. The cost of honouring the real setting is paid once per viewer, not per
 * moment: [people] is a cache the caller may seed with rows it already holds (the
 * viewer's friends; keyed by id) and that fills in place, `prepare` point-reads only the ids still missing —
 * deduped across every moment of the run — and the two `blocks` reads (people
 * the viewer blocked, people who blocked the viewer) are bounded and happen
 * once. A blocked person's reaction is dropped in both directions, as a
 * blocked person's comment is.
 */
async function reactorLens(
  ctx: any,
  viewerId: any,
  lens: Awaited<ReturnType<typeof lensFor>>,
  people: Map<string, any>,
): Promise<ReactorLens> {
  const [blockedByMe, blockedMe] = await Promise.all([
    ctx.db
      .query("blocks")
      .withIndex("by_user", (q: any) => q.eq("userId", viewerId))
      .take(1000),
    ctx.db
      .query("blocks")
      .withIndex("by_blocked", (q: any) => q.eq("blockedUserId", viewerId))
      .take(1000),
  ]);
  const blocked = new Set<string>([
    ...blockedByMe.map((b: any) => b.blockedUserId.toString()),
    ...blockedMe.map((b: any) => b.userId.toString()),
  ]);
  return {
    lens,
    hidden: (id) => blocked.has(id.toString()),
    user: (id) => people.get(id.toString()),
    async prepare(reactions) {
      const missing = new Set<string>();
      for (const r of reactions) {
        const k = r.userId.toString();
        if (!people.has(k) && !blocked.has(k)) missing.add(k);
      }
      if (missing.size === 0) return;
      const ids = [...missing];
      // B6 (R2): a reactor's name and photo level come from `profiles`, so a
      // reactor's presence or any other users write does not re-run the board.
      // Until `backfillProfiles` has made the row, the users row stands in.
      const docs = await Promise.all(
        ids.map(async (id) => {
          const p = await profileOf(ctx, id);
          return p ? userLikeOfProfile(p) : await ctx.db.get(id as any);
        }),
      );
      ids.forEach((id, i) => people.set(id, docs[i]));
    },
  };
}

/**
 * Resolves one user's Feed visibility, applying the defaults.
 *
 * The whole `users.visibility` object fails closed — an absent key means
 * "nobody" — and that is right for avatar and presence. The Feed inverts it
 * for two of its three keys, because a board nobody opted into is a dead
 * board: `feed` and `puzzle` default to sharing with friends, `pointsPast`
 * defaults to today-only. Spelled out once, here, so no caller re-derives it.
 */
function visibilityOf(user: any) {
  const vis = user?.visibility ?? {};
  return {
    feed: vis.feed !== "nobody",
    points: vis.points !== "nobody",
    puzzle: vis.puzzle !== "nobody",
    pointsPast: vis.pointsPast === "friends",
  };
}

/**
 * Whether [viewerId] may see [moment], honouring its author's settings.
 *
 * Centralised because "every surface respects the setting" is not something
 * three separate hand-written checks can promise — one of them will drift. Any
 * new read path calls THIS, and the only correct way to skip it is to be the
 * author.
 *
 * Note the split: a tagged row is a POINT and obeys `points`; an untagged row
 * is a HIGHLIGHT and obeys `feed`. They are separate settings because sharing
 * your running joke but not your camera roll is a reasonable position.
 */
export async function canSeeMoment(ctx: any, viewerId: any, moment: any) {
  if (moment.userId === viewerId) return true;
  const link = await ctx.db
    .query("friendships")
    .withIndex("by_pair", (q: any) =>
      q.eq("userId", viewerId).eq("friendId", moment.userId)
    )
    .first();
  if (!link || link.status !== "accepted") return false;
  const author = await ctx.db.get(moment.userId);
  if (!author) return false;
  const vis = visibilityOf(author);
  return moment.tag === undefined ? vis.feed : vis.points;
}

/** The ids of everyone [userId] has an accepted friendship with. */
async function friendIdsOf(
  ctx: any,
  userId: Id<"users">,
): Promise<Id<"users">[]> {
  const rows = await ctx.db
    .query("friendships")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .collect();
  // An accepted friendship is always TWO directed rows, so scanning by_user
  // alone is complete. Pending rows are one-directional and must not appear.
  return rows
    .filter((f: any) => f.status === "accepted")
    .slice(0, MAX_FANOUT)
    .map((f: any) => f.friendId);
}

/**
 * Everything the board renders for one day, in one payload.
 *
 * ONE subscription, deliberately. This app runs ~15 live queries app-wide and
 * the codebase repeatedly refuses to add more; four pillars modelled as four
 * subscriptions would be a 25% increase for one screen. The activity tail
 * pages separately through `archive`, which is a one-shot read.
 */
export const board = query({
  args: {
    userId: v.id("users"),
    // The viewer's local day. The server cannot derive this — it has no idea
    // what zone the phone is in, and guessing UTC puts everyone west of
    // Greenwich on yesterday's board all evening.
    dayKey: v.string(),
  },
  handler: async (ctx, { userId, dayKey }) => {
    const now = Date.now();
    const friendIds = await friendIdsOf(ctx, userId);
    const lens = await lensFor(ctx, userId);

    // Blocking: `blockUser` deletes both friendship rows, so a blocked person
    // is already absent from the fan-out above and their content cannot reach
    // this board. Nothing further to filter — but that is a consequence of the
    // friendship model, not an accident, so it is written down here.
    // Typed all the way through from `friendIdsOf`, so `ctx.db.get(playerId)`
    // below resolves to a user row. While these were `any[]`, `db.get` fell
    // back to the union of every table's document type and `player.name` did
    // not exist on it — on the line that builds the scoreboard's names.
    const authorIds: Id<"users">[] = [userId, ...friendIds];

    // Each friend's `users` row, read once here and reused by the puzzle loop
    // below, which needs the same row for its visibility check and name.
    const authors = new Map<Id<"users">, any>();
    // Reactors' live rows, deduped across the whole run; shares `authors` so a
    // friend who both posts and reacts is read once. Filled in place below.
    const reactorRows = new Map<string, any>();
    const reactors = await reactorLens(ctx, userId, lens, reactorRows);

    let viewerIdentity: Identity | undefined;
    const out: any[] = [];
    for (const authorId of authorIds) {
      const mine = authorId === userId;

      // Highlights and points are SEPARATE surfaces with separate settings, so
      // this resolves both and filters per row below rather than skipping the
      // author wholesale. Someone who shares their points but not their photos
      // is a real and reasonable position, and the old single check made it
      // unrepresentable.
      let allowHighlights = true;
      let allowPoints = true;
      if (mine) {
        // The viewer's own name from their profile, once per run: the board
        // must not subscribe to the viewer's `users` row.
        viewerIdentity ??= await identityOfProfile(ctx, userId);
      } else {
        // One users read per FRIEND (not per moment). This is the one place
        // the board touches a users row, and it is the reason `board` re-fires
        // on a friend's presence heartbeat. Accepted as the cost of the
        // settings being real; denormalizing a privacy flag onto every moment
        // would mean a change to it silently not applying to older rows.
        // B6 (R2): the friend's PROFILE row (name, photo level, and the feed
        // levels copied there by syncProfile), not their users row, so presence
        // and every other users write stop re-running the board. A profile not
        // yet synced for the feed levels falls back to the users row.
        const prof = await profileOf(ctx, authorId);
        const author =
          prof && prof.feedLevels !== undefined
            ? userLikeOfProfile(prof)
            : await ctx.db.get(authorId);
        // A friend being deleted drops off the board at once (the row is
        // already in hand, so this costs no read).
        if (!author || author.deletingAt !== undefined) continue;
        authors.set(authorId, author);
        reactorRows.set(authorId, author);
        const vis = visibilityOf(author);
        allowHighlights = vis.feed;
        allowPoints = vis.points;
        if (!allowHighlights && !allowPoints) continue;
      }

      // A friend's highlight is listed for its 24h life, not for the VIEWER's
      // calendar day: the author's dayKey is THEIR local day, so a friend a
      // timezone away — or anyone posting just before midnight — wrote under
      // a key this viewer is not asking for, and the highlight was on the
      // notification but missing from the board. Points stay day-scoped: the
      // scoreboard is "today's" by definition.
      const live = (
        await ctx.db
          .query("moments")
          .withIndex("by_user_created", (q: any) =>
            q.eq("userId", authorId).gt("createdAt", now - VISIBLE_MS)
          )
          .collect()
      ).filter((m: any) => m.tag === undefined || m.dayKey === dayKey);
      // Your own board is today's rows PLUS the live window above. Day-only,
      // a highlight posted last night vanished from its author's rail at
      // midnight while friends still saw it for hours.
      let rows = live;
      if (mine) {
        const today = await ctx.db
          .query("moments")
          .withIndex("by_user_day", (q: any) =>
            q.eq("userId", authorId).eq("dayKey", dayKey)
          )
          .collect();
        const ids = new Set(live.map((m: any) => m._id));
        rows = [...live, ...today.filter((m: any) => !ids.has(m._id))];
      }

      for (const m of rows) {
        // Your own expired moments stay on your board for the rest of your
        // local day — you should be able to see what you posted this morning
        // even once friends can't.
        if (!mine && m.expiresAt <= now) continue;
        // A tagged row is a POINT, an untagged one is a HIGHLIGHT, and each
        // obeys its own setting.
        if (!mine && !(m.tag === undefined ? allowHighlights : allowPoints)) {
          continue;
        }

        // Bounded (R4): the board renders per-emoji counts and a reactor
        // list, never the full roll of a runaway moment.
        const reactions = await ctx.db
          .query("momentReactions")
          .withIndex("by_moment", (q: any) => q.eq("momentId", m._id))
          .take(BOARD_REACTIONS_CAP);
        await reactors.prepare(reactions);

        const seenRow = mine
          ? null
          : await ctx.db
              .query("momentViews")
              .withIndex("by_moment_viewer", (q: any) =>
                q.eq("momentId", m._id).eq("viewerId", userId)
              )
              .first();

        out.push(
          momentView(m, {
            reactors,
            reactions,
            seen: mine || seenRow !== null,
            mine,
            viewerId: userId,
            author: mine ? viewerIdentity : identityOfRow(authors.get(authorId)),
          })
        );
      }
    }

    out.sort((a, b) => b.createdAt - a.createdAt);

    // ── The daily puzzle ────────────────────────────────────────────────────
    // Carried in THIS payload rather than a query of its own. Four pillars
    // modelled as four subscriptions would be a 25% increase in the app's
    // whole live-query budget for one screen; folding the puzzle in also means
    // a friend's score lands on your board the instant they finish, which is
    // most of the point of having a scoreboard at all.
    const answer = answerFor(dayKey);
    const scores: any[] = [];
    let mine: any = null;
    // Every finished daily-game result on this board, the viewer's and their
    // friends', for the Activity list. Filled inside the puzzle loop below.
    const plays: any[] = [];
    let myGameRows: any[] = [];

    for (const playerId of authorIds) {
      const isMe = playerId === userId;
      let playerName = "";
      if (!isMe) {
        let player = authors.get(playerId);
        if (!player) {
          // Not loaded above (a friend who was skipped there): profile first.
          const prof = await profileOf(ctx, playerId);
          player =
            prof && prof.feedLevels !== undefined
              ? userLikeOfProfile(prof)
              : await ctx.db.get(playerId);
        }
        if (!player) continue;
        if (!visibilityOf(player).puzzle) continue;
        // The scoreboard needs a name, and this row is already loaded for the
        // visibility check — so it costs nothing here, where a separate lookup
        // per score would be another users read inside a subscribed query.
        playerName = player.name ?? player.username;
      }

      // The four daily games ride the same loop and the same gate: the
      // `visibility.puzzle` switch covers every daily (see `games.standings`),
      // and the player row it needs is already loaded above. One indexed read
      // per player, and it has to run before the puzzle check below, because
      // somebody who played Queens but skipped the code still played.
      //
      // A friend's rows come through `by_user_day_finished` with a floor on
      // `finishedAt`. An unset `finishedAt` sorts below every number, so their
      // in-progress boards are outside the read range entirely: a start, hint
      // or autosave of theirs no longer re-runs this subscription. The viewer's
      // own read still takes every started row, for the band below.
      const gameRows = isMe
        ? await ctx.db
            .query("gameResults")
            .withIndex("by_user_day_game", (q: any) =>
              q.eq("userId", playerId).eq("dayKey", dayKey)
            )
            .collect()
        : await ctx.db
            .query("gameResults")
            .withIndex("by_user_day_finished", (q: any) =>
              q.eq("userId", playerId).eq("dayKey", dayKey).gt("finishedAt", 0)
            )
            .collect();
      if (isMe) myGameRows = gameRows;
      for (const g of gameRows) {
        // Unfinished boards stay private for the same reason an in-progress
        // puzzle attempt does, a few lines down.
        if (g.finishedAt === undefined) continue;
        plays.push({
          userId: playerId,
          name: playerName,
          game: g.game,
          solved: g.solved,
          gaveUp: g.gaveUp,
          durationMs: g.durationMs,
          finishedAt: g.finishedAt,
          // Advisory, like on the hub: shown next to a result, never ranked.
          hintsUsed: g.hintsUsed ?? 0,
          mistakes: g.mistakes ?? 0,
        });
      }

      // Same split as the games above: the viewer needs their in-progress
      // attempt for `mine`, a friend's is never shown, so a friend's read is
      // finished-only and their guesses do not re-run this subscription.
      // `puzzle.guess` sets `finishedAt` on a solve AND on the last guess.
      const row = isMe
        ? await ctx.db
            .query("puzzleResults")
            .withIndex("by_user_day", (q: any) =>
              q.eq("userId", playerId).eq("dayKey", dayKey)
            )
            .first()
        : await ctx.db
            .query("puzzleResults")
            .withIndex("by_user_day_finished", (q: any) =>
              q.eq("userId", playerId).eq("dayKey", dayKey).gt("finishedAt", 0)
            )
            .first();
      if (!row) continue;

      const finished = row.solved || row.finishedAt !== undefined;
      if (isMe) {
        mine = {
          guesses: row.guesses,
          // Ordered per-slot status, unlike `scores[].feedback` below — this
          // is the player's own attempt, so revealing which slot is right
          // leaks nothing to anyone who hasn't played.
          feedback: row.guesses.map((g: number[]) => ({
            ...score(g, answer),
            slots: pegsForSlots(g, answer),
          })),
          solved: row.solved,
          done: finished,
          // Same rule as the guess mutation: the code is revealed only once
          // the player can no longer act on it.
          answer: finished && !row.solved ? answer : undefined,
          // The viewer's own "told friends" state, for the same reason
          // `games.standings` carries it on `mine` only: whether somebody
          // pressed that is about their notification habits, not the board.
          shared: row.sharedAt !== undefined,
          // Guesses allowed today (6 + any bought) and how many more could be
          // bought; out of guesses with extraLeft > 0, the app offers one.
          limit: limitOf(row),
          extraLeft: MAX_EXTRA_GUESSES - (row.extraGuesses ?? 0),
        };
      }
      // A friend's IN-PROGRESS attempt is deliberately not exposed — not the
      // guess count, not the feedback. Knowing someone is on their fifth try
      // leaks how hard today is, and watching a live counter turns a quiet
      // daily puzzle into a race.
      if (!finished) continue;
      scores.push({
        userId: playerId,
        name: playerName,
        solved: row.solved,
        guessCount: row.guesses.length,
        finishedAt: row.finishedAt ?? row.updatedAt,
        // The emoji grid is derived from feedback, so it ships as counts and
        // the client renders it — no second encoding to keep in step.
        feedback: row.guesses.map((g: number[]) => score(g, answer)),
      });
    }

    // Solved first, then fewest guesses; every unsolved X/6 is one group
    // below. Only what the board shows decides a place: equal results SHARE a
    // `place` (1, 1, 2) and are never split by finish time or id. Within a tie
    // the order is by name, only so rows hold still between renders (the
    // leaderboard animates by identity); the client re-sorts tied names in its
    // own locale. The viewer's own row sorts as "" here: reading their users
    // row just for a tie order would put their own presence heartbeat on this
    // subscription.
    const shown = (r: any) => (r.solved ? r.guessCount : -1);
    scores.sort((a, b) => {
      if (a.solved !== b.solved) return a.solved ? -1 : 1;
      const d = shown(a) - shown(b);
      if (d !== 0) return d;
      return byNameThenId(a, b);
    });
    const places = competitionPlaces(scores, shown);
    scores.forEach((s, i) => {
      s.place = places[i];
    });

    // ── The daily games ─────────────────────────────────────────────────────
    // The viewer's own rows, read in the loop above. The band needs to show
    // four tiles reading "solved in 1:42" or "not played", which is what makes
    // a game people already own discoverable rather than something they have
    // to remember to go and look for. Friends' FINISHED results ride along in
    // `plays` for the Activity list, hints and mistakes included; the full
    // per-game leaderboards (ranking, streaks, faces) stay on the hub, which
    // `games.standings` serves one-shot when it opens.
    const games = myGameRows.map((row: any) => ({
      game: row.game,
      solved: row.solved,
      gaveUp: row.gaveUp,
      durationMs: row.durationMs,
      started: true,
      finished: row.finishedAt !== undefined,
    }));

    return {
      moments: out,
      serverNow: now,
      puzzle: { slots: SLOTS, maxGuesses: MAX_GUESSES, mine, scores },
      games,
      plays,
    };
  },
});

/**
 * Publishes a moment.
 *
 * Takes `dayKey` from the client for the timezone reason above, but derives
 * `createdAt`/`expiresAt` from the server clock so a wrong device clock cannot
 * pin something to the top of a friend's board indefinitely.
 */
export const post = mutation({
  args: {
    userId: v.id("users"),
    dayKey: v.string(),
    tag: v.optional(v.string()),
    caption: v.optional(v.string()),
    mediaStorageId: v.optional(v.id("_storage")),
    posterStorageId: v.optional(v.id("_storage")),
    mediaKind: v.optional(v.string()),
    // A link the highlight carries, with the preview the author's device
    // built for it. Its picture is `posterStorageId` (not on a video, whose
    // poster is the frame). Additive: older builds never send it.
    link: v.optional(
      v.object({
        url: v.string(),
        title: v.optional(v.string()),
        description: v.optional(v.string()),
        siteName: v.optional(v.string()),
      })
    ),
  },
  handler: async (
    ctx,
    { userId, dayKey, tag, caption, mediaStorageId, posterStorageId, mediaKind, link }
  ) => {
    const user = await getLiveUser(ctx, userId);
    if (!user) throw new Error("USER_NOT_FOUND");
    await claimUpload(ctx, mediaStorageId, userId, "media");
    await claimUpload(ctx, posterStorageId, userId, "media");

    if (tag !== undefined && !TAGS.has(tag)) throw new Error("UNKNOWN_TAG");

    // A moment has to be *something*. Media-less tagged points are legitimate
    // ("washed the car, it rained" needs no photo) but an empty row is not.
    let text = caption?.trim();
    const cleanLink = cleanMomentLink(link);
    if (link && !cleanLink) throw new Error("BAD_LINK");
    if (!mediaStorageId && !text && !cleanLink) throw new Error("EMPTY_MOMENT");
    if (text && text.length > MAX_CAPTION) throw new Error("CAPTION_TOO_LONG");

    // The objectionable-text filter. A moment reaches the author's friends,
    // so the strict policy applies when the AUTHOR is a child; an adult's
    // caption is masked. Reading every viewer to ask whether one of them is a
    // child would put a fan-out on every post for a rare hit.
    if (text && hasHit(text)) {
      text = await screenAndReport(ctx, {
        text,
        authorId: userId,
        childInvolved: user.accountType === ACCOUNT_CHILD,
        surface: "moment",
      });
    }

    // Parental controls. Only the media path is gated: a child writing a
    // one-line point to their own family board is not what mediaEnabled is
    // defending against, and gating it would be surprising. Server-side first
    // — the client gate is cosmetic, as FamilyService's own doc says.
    if (mediaStorageId) await assertChildPolicy(ctx, userId, "mediaEnabled");

    if (tag !== undefined) {
      const today = await ctx.db
        .query("moments")
        .withIndex("by_user_tag_day", (q: any) =>
          q.eq("userId", userId).eq("tag", tag).eq("dayKey", dayKey)
        )
        .collect();
      if (today.length >= MAX_TAGGED_PER_DAY) throw new Error("DAILY_CAP_REACHED");
    }

    const now = Date.now();
    const momentId = await ctx.db.insert("moments", {
      userId,
      dayKey,
      // Written only when set — an untagged row must have NO tag field at all,
      // or it lands inside the scanned prefix of by_user_tag_day. See schema.
      ...(tag !== undefined ? { tag } : {}),
      ...(text ? { caption: text } : {}),
      ...(mediaStorageId ? { mediaStorageId } : {}),
      ...(posterStorageId ? { posterStorageId } : {}),
      ...(mediaKind ? { mediaKind } : {}),
      ...(cleanLink ? { link: cleanLink } : {}),
      createdAt: now,
      expiresAt: now + VISIBLE_MS,
    });
    for (const [field, storageId] of [
      ["mediaStorageId", mediaStorageId],
      ["posterStorageId", posterStorageId],
    ] as const) {
      if (storageId) {
        await attachFile(ctx, storageId, { table: "moments", id: momentId.toString(), field });
      }
    }

    // Tell their friends. Scheduled rather than awaited, exactly as
    // `messages.send` schedules its own push: the fan-out reads one row per
    // friend and talks to APNs, FCM and Web Push, and none of that may sit
    // inside the transaction that decides whether this person's post exists.
    // A push that cannot be assembled is a push that does not arrive, not a
    // post that failed.
    //
    // Every gate lives in `socialPush._momentAudience` — the author's own
    // `feed`/`points` visibility included — so this line is unconditional on
    // purpose. A caller that has to remember to check something is a caller
    // that eventually forgets.
    await ctx.scheduler.runAfter(0, internal.socialPush.sendMomentPush, {
      momentId,
    });

    return momentId;
  },
});

/**
 * One moment, by id, for a notification tap to land on.
 *
 * `board` cannot answer this. It range-scans `by_user_day` with the VIEWER's
 * `dayKey`, so a friend far enough east or west is posting under a different
 * key and their moment is simply not in the payload — which would make a
 * tapped notification land on a board that does not contain the thing it named,
 * intermittently, by timezone, for a minority of pairs. That is exactly the bug
 * class nobody reproduces.
 *
 * Access is `canSeeMoment` plus the same expiry the board applies, so a row
 * this returns is a row the caller could have reached anyway: once a friend's
 * moment has expired it is history, and history is the author's `pointsPast`
 * opt-in (the gate `archive` uses). Without that check an old notification, or
 * just a remembered id, opened a highlight its author believed was gone.
 * Returns `null` rather than throwing for every failure — gone, expired,
 * unfriended, made private since the push went out — because the caller is a
 * tap on a notification that may be hours old, and there is nothing for the
 * person to do about any of them. The Feed falls back to opening the board.
 */
export const moment = query({
  args: { userId: v.id("users"), momentId: v.id("moments") },
  handler: async (ctx, { userId, momentId }) => {
    const m = await ctx.db.get(momentId);
    if (!m) return null;
    if (!(await canSeeMoment(ctx, userId, m))) return null;

    const reactions = await ctx.db
      .query("momentReactions")
      .withIndex("by_moment", (q: any) => q.eq("momentId", momentId))
      .collect();
    const mine = m.userId === userId;
    const seen = mine
      ? true
      : (await ctx.db
          .query("momentViews")
          .withIndex("by_moment_viewer", (q: any) =>
            q.eq("momentId", momentId).eq("viewerId", userId)
          )
          .first()) !== null;

    let authorRow: any = null;
    const lens = await lensFor(ctx, userId);
    if (!mine) {
      const author = await ctx.db.get(m.userId);
      if (!author) return null;
      // Off a friend's board after 24 hours; only their opted-in history may
      // still show it. No extra read: the author row is needed below anyway.
      if (m.expiresAt <= Date.now() && !visibilityOf(author).pointsPast) {
        return null;
      }
      authorRow = author;
    }

    const reactors = await reactorLens(
      ctx,
      userId,
      lens,
      new Map(authorRow ? [[m.userId.toString(), authorRow]] : [])
    );
    await reactors.prepare(reactions);

    return momentView(m, {
      reactors,
      reactions,
      seen,
      mine,
      viewerId: userId,
      author: authorRow
        ? identityOfRow(authorRow)
        : await identityOfProfile(ctx, m.userId),
    });
  },
});

/**
 * Removes a moment and everything hanging off it (`deleteMomentCore`: bounded,
 * with a `moment` job for a long tail of reactions, views or comments). The
 * blob goes too: this is the author asking for it to be gone, which is a
 * different act from a moment merely expiring off friends' boards.
 */
export const remove = mutation({
  args: { userId: v.id("users"), momentId: v.id("moments") },
  handler: async (ctx, { userId, momentId }) => {
    const m = await ctx.db.get(momentId);
    if (!m) return;
    if (m.userId !== userId) throw new Error("NOT_YOUR_MOMENT");
    await deleteMomentCore(ctx, m);
  },
});

/**
 * Marks moments seen, so their unseen ring clears.
 *
 * Batched because the viewer swipes through a rail and firing one mutation per
 * card would be a write storm on a screen the user is passing through.
 * Idempotent — a re-view is not an error and must not insert a second row.
 */
export const markSeen = mutation({
  args: { userId: v.id("users"), momentIds: v.array(v.id("moments")) },
  handler: async (ctx, { userId, momentIds }) => {
    const now = Date.now();
    for (const momentId of momentIds) {
      const existing = await ctx.db
        .query("momentViews")
        .withIndex("by_moment_viewer", (q: any) =>
          q.eq("momentId", momentId).eq("viewerId", userId)
        )
        .first();
      if (existing) continue;
      const m = await ctx.db.get(momentId);
      // Silently skip a moment that vanished mid-swipe rather than throwing —
      // the viewer did nothing wrong and there is no useful client recovery.
      if (!m || m.userId === userId) continue;
      // Also skip anything this viewer is not entitled to. Writing a view row
      // for a hidden moment would leak nothing directly, but it would put the
      // viewer's id on a stranger's content and survive a later privacy change.
      if (!(await canSeeMoment(ctx, userId, m))) continue;
      await ctx.db.insert("momentViews", { momentId, viewerId: userId, viewedAt: now });
    }
  },
});

/**
 * Whether [emoji] is one emoji-ish glyph run rather than text: short (a ZWJ
 * family or a toned couple runs to ~15 UTF-16 units; 32 leaves room), no
 * letters, and digits only inside a keycap (1️⃣).
 */
export function isReactionEmoji(emoji: string): boolean {
  if (emoji.length === 0 || emoji.length > 32) return false;
  if (emoji.trim() !== emoji) return false;
  if (/\p{L}/u.test(emoji)) return false;
  if (/\p{N}/u.test(emoji) && !emoji.includes("\u20E3")) return false;
  return true;
}

/**
 * Adds a reaction. One row per (moment, user, emoji); re-adding is a no-op.
 * Throws `REACTION_LIMIT` past `MAX_MOMENT_REACTIONS_PER_PERSON`.
 */
export const react = mutation({
  args: {
    userId: v.id("users"),
    momentId: v.id("moments"),
    emoji: v.string(),
  },
  handler: async (ctx, { userId, momentId, emoji }) => {
    const m = await ctx.db.get(momentId);
    if (!m) throw new Error("MOMENT_NOT_FOUND");

    // Friendship alone is NOT enough: an author who shares highlights but not
    // points has friends who must not be able to react to a point. Re-checked
    // server-side rather than trusted from the board payload — a client can
    // call this with any moment id, and the board is not an auth token.
    if (!(await canSeeMoment(ctx, userId, m))) throw new Error("NOT_A_FRIEND");

    // Any emoji, now that the viewer opens the full picker — but an emoji,
    // not a message smuggled into a reaction pill on someone's photo.
    if (!isReactionEmoji(emoji)) throw new Error("INVALID_EMOJI");

    const mine = await ctx.db
      .query("momentReactions")
      .withIndex("by_moment_user", (q: any) =>
        q.eq("momentId", momentId).eq("userId", userId)
      )
      .collect();
    const existing = mine.find((r: any) => r.emoji === emoji);
    if (existing) return existing._id;
    // Checked after the idempotency read, so re-sending one you already have
    // at the cap is still the quiet no-op it always was.
    if (mine.length >= MAX_MOMENT_REACTIONS_PER_PERSON) {
      throw new Error("REACTION_LIMIT");
    }

    const id = await ctx.db.insert("momentReactions", {
      momentId,
      userId,
      emoji,
      createdAt: Date.now(),
    });
    // Off the transaction; every gate is in `socialPush._reactionAudience`.
    await ctx.scheduler.runAfter(0, internal.socialPush.sendReactionPush, {
      momentReactionId: id,
    });
    return id;
  },
});

/** Removes one of your own reactions. Absent is not an error. */
export const unreact = mutation({
  args: {
    userId: v.id("users"),
    momentId: v.id("moments"),
    emoji: v.string(),
  },
  handler: async (ctx, { userId, momentId, emoji }) => {
    const existing = await ctx.db
      .query("momentReactions")
      .withIndex("by_moment_user", (q: any) =>
        q.eq("momentId", momentId).eq("userId", userId)
      )
      .filter((q: any) => q.eq(q.field("emoji"), emoji))
      .first();
    if (existing) await ctx.db.delete(existing._id);
  },
});

/**
 * A person's moment history, newest first.
 *
 * Timestamp-cursor pagination in the shape roomContent.ts uses — NOT
 * `.paginate()`, which appears only in migrations.ts here.
 *
 * Your own archive is complete and permanent. A friend's is gated on their
 * `pointsPast` setting, which defaults to off: today is shared, history is
 * opt-in. That default is the whole reason the setting exists, so a missing
 * value must never read as "yes".
 */
export const archive = query({
  args: {
    userId: v.id("users"),
    // Absent means "my own archive".
    ofUserId: v.optional(v.id("users")),
    beforeTimestamp: v.optional(v.number()),
    limit: v.optional(v.number()),
  },
  handler: async (ctx, { userId, ofUserId, beforeTimestamp, limit }) => {
    const target = ofUserId ?? userId;
    const mine = target === userId;

    if (!mine) {
      const link = await ctx.db
        .query("friendships")
        .withIndex("by_pair", (q: any) =>
          q.eq("userId", userId).eq("friendId", target)
        )
        .first();
      if (!link || link.status !== "accepted") throw new Error("NOT_A_FRIEND");

      const author = await getLiveUser(ctx, target);
      if (!author) throw new Error("USER_NOT_FOUND");
      const vis = visibilityOf(author);
      // History is gated first — it is the setting that says "you may look
      // back at all". Then each row still has to clear its own type's setting,
      // below, so opening your past does not retroactively share a category
      // you keep private today.
      if (!vis.pointsPast) throw new Error("HISTORY_PRIVATE");
      if (!vis.feed && !vis.points) throw new Error("HISTORY_PRIVATE");
    }

    // Resolved once for the whole page rather than per row: `canSeeMoment`
    // would re-read the same users doc for every item, and inside a paged read
    // that is the difference between one lookup and sixty.
    let allowHighlights = true;
    let allowPoints = true;
    const lens = await lensFor(ctx, userId);
    const reactorRows = new Map<string, any>();
    const reactors = await reactorLens(ctx, userId, lens, reactorRows);
    let authorRow: any = null;
    if (!mine) {
      const author = await ctx.db.get(target);
      authorRow = author;
      reactorRows.set(target.toString(), author);
      const vis = visibilityOf(author);
      allowHighlights = vis.feed;
      allowPoints = vis.points;
    }

    const take = Math.min(limit ?? 30, 60);
    const rows = await ctx.db
      .query("moments")
      .withIndex("by_user_created", (q: any) => {
        const base = q.eq("userId", target);
        return beforeTimestamp === undefined
          ? base
          : base.lt("createdAt", beforeTimestamp);
      })
      .order("desc")
      .take(take + 1);

    const page = rows.slice(0, take);
    const items = [];
    // Your own page: one read of your row, only if there is a row to name.
    let own: Identity | undefined;
    const ownRow = async () => (own ??= await identityOfProfile(ctx, target));
    for (const m of page) {
      if (!mine && !(m.tag === undefined ? allowHighlights : allowPoints)) {
        continue;
      }
      const reactions = await ctx.db
        .query("momentReactions")
        .withIndex("by_moment", (q: any) => q.eq("momentId", m._id))
        .collect();
      await reactors.prepare(reactions);
      items.push(
        momentView(m, {
          reactors,
          reactions,
          seen: true,
          mine,
          viewerId: userId,
          author: authorRow ? identityOfRow(authorRow) : await ownRow(),
        })
      );
    }
    return { items, hasMore: rows.length > take };
  },
});
