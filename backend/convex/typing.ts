import { mutation, query } from "./functions";
import { v } from "convex/values";
import { canSeeAs } from "./visibilityPoint";
import { canReadRoom } from "./roomAccess";
import { nameResolver } from "./profileCopyGate";
import { MAX_WHISPER_RECIPIENTS } from "./whisperCore";
import { callerDrawsWhispers } from "./sessionCore";

const TYPING_TTL_MS = 8000; // safety net — clearTyping fires after 3s inactivity, heartbeat every 2s

/**
 * How stale a typing row must be before a heartbeat actually rewrites it.
 *
 * The client beats every 2s while a key is moving, and each beat used to patch
 * the row unconditionally. That patch is not a cheap write: it re-fires
 * `getTypingUsers` for everyone in the room AND `getTypingForUser` — a global,
 * whole-session subscription that walks every room the viewer is in — for every
 * member. Four people typing at once meant two writes a second, each fanning
 * out across the room, on the machine already struggling to serve their
 * messages. Typing indicators are the least important thing on the screen and
 * they were among the loudest things on the wire.
 *
 * Skipping the write while the row is fresh makes most beats pure reads, at no
 * cost to what anyone sees: the indicator is driven by `TYPING_TTL_MS`, so all
 * that matters is that the row is rewritten comfortably before it ages out.
 * At a 2s beat this halves the writes and leaves a 4s margin — even a client
 * that misses a beat entirely refreshes at 6s, still inside the 8s window.
 *
 * Keep this comfortably below [TYPING_TTL_MS], for the same reason
 * `PRESENCE_WRITE_INTERVAL_MS` sits below `PRESENCE_OFFLINE_MS`: cross them and
 * a user who is actively typing starts flickering out of their own indicator.
 */
const TYPING_REFRESH_MS = 4000;

/**
 * Shape both typing queries return per typist. Deliberately mirrors the keys
 * `ChatUser.fromJson` reads on the client, so the indicator can render a real
 * `UserAvatar` without a bespoke model.
 *
 * Built from the typist's `profiles` row — never `ctx.db.get(userId)` — so
 * neither query subscribes to the typist's `users` document:
 * `getTypingForUser` is a global, whole-session subscription. The avatar still
 * goes through the viewer's lens — `canSee` only reads
 * `subject._id`/`subject.visibility`, both of which a synthetic subject
 * supplies, so this reuses the one real privacy check in `visibility.ts`
 * rather than re-deriving it.
 */
function typistOf(canSeeAvatar: boolean, row: any, name: string, face: any) {
  return {
    _id: row.userId,
    username: "",
    name,
    // When this indicator stops being true, by the server's clock. A query
    // that compares against `Date.now()` is cached until the table changes,
    // not until time passes, so a typist whose phone died mid-word kept
    // "typing" in every subscription, and a client opening the room minutes
    // later was served that cached answer. The client hides the typist once
    // this passes (see `ChatRepository.typingIn`). Old builds ignore it.
    typingUntil: row.updatedAt + TYPING_TTL_MS,
    avatarStorageId: canSeeAvatar ? face.avatarStorageId : undefined,
    // Typed in whisper mode: only the list ever receives this row.
    ...(Array.isArray(row.whisperTo) ? { whisper: true } : {}),
  };
}

/**
 * Whether [viewer] may see [row]'s typing indicator. A row typed in whisper
 * mode (`whisperTo`) is the people on its list's alone: nobody else learns the
 * typist is typing at all.
 */
function typingVisibleTo(viewer: any, row: any, ctx: object): boolean {
  if (!Array.isArray(row.whisperTo)) return true;
  if (!viewer) return false;
  if (!callerDrawsWhispers(ctx)) return false;
  const me = viewer.toString();
  return row.whisperTo.some((id: any) => id.toString() === me);
}

/** Most live typists one room read returns; a room never has this many at once. */
const MAX_LIVE_TYPISTS = 20;
/** Most rooms one `getTypingForUser` call may watch via `roomIds`. */
export const TYPING_ROOM_IDS_CAP = 30;

/**
 * The room's rows that are still true, read as an index RANGE so expired rows
 * (people who stopped typing long ago, and rows `clearTyping` zeroed) are
 * outside what the subscription reads at all, instead of being collected and
 * filtered. Costs ~one doc per live typist, not one per person who ever typed.
 */
async function liveTypingRows(ctx: any, roomId: any, now: number) {
  return await ctx.db
    .query("typingIndicators")
    .withIndex("by_room_updated", (q: any) =>
      q.eq("roomId", roomId).gt("updatedAt", now - TYPING_TTL_MS),
    )
    .take(MAX_LIVE_TYPISTS);
}

/**
 * A typist's avatar and its visibility level: the profile row (a point read,
 * and profiles rarely change, so safe in a subscription). Never a `users` read.
 */
async function faceOf(ctx: any, row: any) {
  const profile = await ctx.db
    .query("profiles")
    .withIndex("by_user", (q: any) => q.eq("userId", row.userId))
    .first();
  if (profile) {
    return { avatarStorageId: profile.avatarStorageId, level: profile.avatarLevel };
  }
  return { avatarStorageId: undefined, level: undefined };
}

export const setTyping = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    // Whisper mode: only these people see the indicator (nothing is validated
    // against the roster: a wrong list can only hide the indicator from more
    // people, never show it to more).
    whisperTo: v.optional(v.array(v.id("users"))),
  },
  handler: async (ctx, { roomId, userId, whisperTo }) => {
    if (!(await canReadRoom(ctx, roomId, userId))) return;
    const audience = whisperTo
      ? [...new Set(whisperTo.map((id) => id.toString()))]
          .sort()
          .slice(0, MAX_WHISPER_RECIPIENTS)
          .map((id) => id as any)
      : undefined;
    const existing = await ctx.db
      .query("typingIndicators")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId).eq("userId", userId))
      .first();

    const now = Date.now();

    // Still fresh — the row already says "typing" and will keep saying it for
    // seconds yet. Returning here skips the write, so a suppressed beat costs
    // one indexed lookup and nothing else.
    // Unless the audience changed: switching whisper mode on or off must take
    // effect at once, or a public "typing" lingers into a whisper (or the other
    // way round) for the rest of the throttle window.
    const sameAudience =
      JSON.stringify(existing?.whisperTo ?? null) === JSON.stringify(audience ?? null);
    if (
      existing &&
      sameAudience &&
      now - (existing.writtenAt ?? existing.updatedAt) < TYPING_REFRESH_MS
    ) {
      return;
    }

    if (existing) {
      await ctx.db.patch(existing._id, { updatedAt: now, writtenAt: now, whisperTo: audience });
    } else {
      await ctx.db.insert("typingIndicators", {
        roomId,
        userId,
        updatedAt: now,
        writtenAt: now,
        ...(audience ? { whisperTo: audience } : {}),
      });
    }
  },
});

export const clearTyping = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
  },
  handler: async (ctx, { roomId, userId }) => {
    const existing = await ctx.db
      .query("typingIndicators")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId).eq("userId", userId))
      .first();
    // Hidden, not deleted: an absent row let the next `setTyping` skip the
    // refresh throttle, so a set/clear loop wrote on every call. `writtenAt`
    // is left alone so the throttle still counts the last real write. Zeroed
    // and idle rows are swept after a day (`retention.gcIdleTyping`), so the
    // table no longer keeps a row for everyone who ever typed.
    if (existing && existing.updatedAt !== 0) {
      await ctx.db.patch(existing._id, { updatedAt: 0 });
    }
  },
});

/// Returns `{ rooms: { roomId: [typerName, …] }, until: { roomId: ms } }` for
/// the rooms on screen (`roomIds`, capped at [TYPING_ROOM_IDS_CAP]). Access is
/// one point read per room (`canReadRoom`) and nothing else is read: no scan of
/// the viewer's memberships, which every roster change would re-run. A room the
/// viewer cannot read, or where nobody else is typing, is absent.
///
/// Plain names, not the richer `typistOf` shape: the room list only renders a
/// label. The in-room indicator, which does need avatars, uses `getTypingUsers`.
/// `until[roomId]` is when that room's newest indicator expires.
export const getTypingForUser = query({
  args: {
    userId: v.id("users"),
    roomIds: v.array(v.id("rooms")),
    /** Sent by the app (`chat_repository.dart`); the answer is always `{ rooms, until }` now. */
    withUntil: v.optional(v.boolean()),
  },
  handler: async (ctx, { userId, roomIds }) => {
    const now = Date.now();
    const memberships: { roomId: any }[] = [];
    const seen = new Set<string>();
    for (const id of roomIds.slice(0, TYPING_ROOM_IDS_CAP)) {
      if (seen.has(id.toString())) continue;
      seen.add(id.toString());
      if (await canReadRoom(ctx, id, userId)) memberships.push({ roomId: id });
    }

    const result: Record<string, string[]> = {};
    const until: Record<string, number> = {};
    const whisperRooms: string[] = [];
    // One profile lookup per distinct typist across every room.
    const nameFor = nameResolver(ctx);
    for (const m of memberships) {
      const indicators = await liveTypingRows(ctx, m.roomId, now);

      const active = indicators.filter(
        (t: any) =>
          t.userId.toString() !== userId.toString() && typingVisibleTo(userId, t, ctx),
      );

      if (active.length > 0) {
        const names = (
          await Promise.all(active.map((t: any) => nameFor(t.userId)))
        ).filter((n): n is string => Boolean(n));
        if (names.length > 0) {
          result[m.roomId.toString()] = names;
          // Every typist the viewer can see here is whispering to them.
          if (active.every((t: any) => Array.isArray(t.whisperTo))) {
            whisperRooms.push(m.roomId.toString());
          }
          until[m.roomId.toString()] =
            Math.max(...active.map((t: any) => t.updatedAt)) + TYPING_TTL_MS;
        }
      }
    }
    return { rooms: result, until, whisperRooms };
  },
});

export const getTypingUsers = query({
  args: { roomId: v.id("rooms"), currentUserId: v.id("users") },
  handler: async (ctx, { roomId, currentUserId, userId }) => {
    if (!(await canReadRoom(ctx, roomId, userId))) return [];
    const now = Date.now();
    const indicators = await liveTypingRows(ctx, roomId, now);

    // Self is dropped; expired rows were never read (see `liveTypingRows`).
    const active = indicators.filter(
      (t: any) =>
        t.userId.toString() !== currentUserId.toString() && typingVisibleTo(userId, t, ctx),
    );

    const nameFor = nameResolver(ctx);
    const typists = await Promise.all(
      active.map(async (t: any) => {
        const name = await nameFor(t.userId);
        // A deleted (or unresolvable) typist is not shown.
        if (name === "") return null;
        const face = await faceOf(ctx, t);
        // Point probes for the 1-2 typists, not `lensFor`'s scan of every
        // friendship the viewer has.
        const canSeeAvatar = await canSeeAs(
          ctx,
          currentUserId,
          t.userId,
          face.level,
          "avatar",
        );
        return typistOf(canSeeAvatar, t, name, face);
      }),
    );
    return typists.filter((x) => x !== null);
  },
});
