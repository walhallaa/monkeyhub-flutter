import { v } from "convex/values";
import { callerSessionId } from "./sessionCore";
import { mutation, query } from "./functions";
import { lensFor } from "./visibility";
import { receiptOf, stateOf } from "./roomState";
import {
  MAX_WHISPER_RECIPIENTS,
  isWhisper,
  whisperAudience,
  readinessOf,
  whispersAllowedFor,
} from "./whisperCore";

/**
 * Whispers' two small public calls (docs/design/whispers.html 6.5):
 *
 *  - `candidates`: who the picker may offer, and whether each can receive one.
 *  - `markDeviceReady`: a build that can draw a whisper says so, once per device.
 *
 * `rooms:setWhispersAllowed` lives with the other group settings.
 */

/** Roster rows one `candidates` call reads (a page; whispers cap at 32 anyway). */
const CANDIDATE_PAGE = 200;
const BLOCK_READ_CAP = 1000;

/**
 * The people the viewer could whisper to in [roomId], one-shot (never
 * subscribed). The viewer is excluded, and so is anyone blocked in either
 * direction. `ready` is the readiness rule: a person is ready when every
 * device that counts (live session, or seen in the last 30 days) can draw a
 * whisper, and at least one counts. A non-member, or a room where whispers are
 * off, gets `allowed: false` and nobody.
 *
 * Cost: one membership read, one roster page (<= 200), the viewer's block lists
 * (two bounded reads) and two bounded reads per listed person for readiness.
 * `capped` says the roster had more than a page.
 */
export const candidates = query({
  args: { roomId: v.id("rooms") },
  returns: v.object({
    allowed: v.boolean(),
    max: v.number(),
    capped: v.boolean(),
    people: v.array(v.object({ userId: v.id("users"), ready: v.boolean() })),
  }),
  handler: async (ctx, { roomId, userId }) => {
    const none = { allowed: false, max: MAX_WHISPER_RECIPIENTS, capped: false, people: [] };
    const room = await ctx.db.get(roomId);
    if (!room) return none;
    const mine = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId).eq("userId", userId))
      .first();
    if (!mine) return none;
    const allowed = whispersAllowedFor(room) && room.memberCount >= 3;
    if (!allowed) return none;

    const roster = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId))
      .take(CANDIDATE_PAGE + 1);
    const capped = roster.length > CANDIDATE_PAGE;

    const [iBlocked, blockedMe] = await Promise.all([
      ctx.db.query("blocks").withIndex("by_user", (q) => q.eq("userId", userId)).take(BLOCK_READ_CAP),
      ctx.db.query("blocks").withIndex("by_blocked", (q) => q.eq("blockedUserId", userId)).take(BLOCK_READ_CAP),
    ]);
    const excluded = new Set<string>([userId.toString()]);
    for (const b of iBlocked) excluded.add(b.blockedUserId.toString());
    for (const b of blockedMe) excluded.add(b.userId.toString());

    const ids = roster
      .slice(0, CANDIDATE_PAGE)
      .map((m) => m.userId)
      .filter((id) => !excluded.has(id.toString()));
    const ready = await readinessOf(ctx, ids);
    return {
      allowed: true,
      max: MAX_WHISPER_RECIPIENTS,
      capped,
      people: ids.map((id) => ({ userId: id, ready: ready.get(id.toString()) === true })),
    };
  },
});

/**
 * "This build can draw a whisper." Idempotent: a device already marked writes
 * nothing. Only the caller's own device row is touched; an unknown device is a
 * silent no-op (the build calls this after registering, so the row exists).
 */
export const markDeviceReady = mutation({
  args: { deviceId: v.string() },
  // True once the calling session says ready. That flag is what makes
  // whispers exist on this device (sessionCore.callerDrawsWhispers) and what
  // the picker reads; the device row's copy is kept for older readers.
  returns: v.boolean(),
  handler: async (ctx, { userId, deviceId }) => {
    const sessionId = callerSessionId(ctx);
    const session = sessionId ? await ctx.db.get(sessionId) : null;
    if (!session || session.userId !== userId) return false;
    // One patch per session lifetime. It re-runs this device's subscriptions
    // once (they all read the session row), which is how whispers already in
    // its rooms appear the moment it updates.
    if (session.whisperReady !== true) {
      await ctx.db.patch(session._id, { whisperReady: true });
    }
    const row = await ctx.db
      .query("userDevices")
      .withIndex("by_user_device", (q) => q.eq("userId", userId).eq("deviceId", deviceId))
      .first();
    if (row && row.whisperReady !== true) {
      await ctx.db.patch(row._id, { whisperReady: true });
    }
    return true;
  },
});

/** Whispers `seen` answers per run (the on-screen ones). */
const SEEN_MAX_MESSAGES = 50;

/**
 * Per-message "seen by N of M" for the AUTHOR's own whispers, one subscription
 * per open room. [messageIds] are the whispers on screen (capped at 50); ids
 * the caller did not author, or that are not whispers, are ignored. `seen` is
 * how many people on the list have read past the message, from the private
 * `roomUserState.readAt`; public cursors never move for a whisper, so this is
 * the only place the fact exists. No times, no names.
 *
 * Cost per run: 1 read per message id (<= 50) + 1 `roomUserState` and 1
 * `roomReceipts` point read per DISTINCT person across all of them (so at most
 * the distinct list members, <= 32 per whisper, typically a handful). The
 * receipts read honours the reader's "seen" visibility: someone who hides it is
 * counted as not seen, like a normal tick. It re-runs when a counted
 * `roomUserState` row changes (a listed person reads the room, or a whisper
 * counter patches), and when a listed message changes (edit, delete).
 */
export const seen = query({
  args: { roomId: v.id("rooms"), messageIds: v.array(v.id("messages")) },
  returns: v.array(
    v.object({ messageId: v.id("messages"), seen: v.number(), of: v.number() }),
  ),
  handler: async (ctx, { roomId, userId, messageIds }) => {
    const ids = messageIds.slice(0, SEEN_MAX_MESSAGES);
    const msgs: any[] = [];
    for (const id of ids) {
      const m: any = await ctx.db.get(id);
      if (
        m &&
        m.roomId.toString() === roomId.toString() &&
        m.userId.toString() === userId.toString() &&
        isWhisper(m)
      ) {
        msgs.push(m);
      }
    }
    if (msgs.length === 0) return [];
    const lens = await lensFor(ctx, userId);
    // One read pair per distinct person, shared across every message.
    const readAt = new Map<string, number>();
    for (const m of msgs) {
      for (const uid of whisperAudience(m)) {
        const key = uid.toString();
        if (key === userId.toString() || readAt.has(key)) continue;
        const [st, rc]: any[] = await Promise.all([
          stateOf(ctx, roomId, uid),
          receiptOf(ctx, roomId, uid),
        ]);
        const visible =
          rc && lens.canSee({ _id: uid, visibility: { seen: rc.seenVisibility } }, "seen");
        readAt.set(key, st && visible ? (st.readAt ?? 0) : -1);
      }
    }
    return msgs.map((m) => {
      const others = whisperAudience(m).filter((u) => u.toString() !== userId.toString());
      let n = 0;
      for (const u of others) if ((readAt.get(u.toString()) ?? -1) >= m.createdAt) n++;
      return { messageId: m._id, seen: n, of: others.length };
    });
  },
});
