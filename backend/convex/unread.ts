import { UNREAD_CAP, unreadForRoom } from "./badges";
import { callerDrawsWhispers } from "./sessionCore";
import { GAP_HORIZON_MS } from "./roomState";

/**
 * Exact unread for one member of one room, without scanning messages
 * (docs/backend/c1-cursors-design.md, "Unread").
 *
 *     unread = room.lastSeq - state.readSeq
 *              - gaps in (readSeq, lastSeq]       (deleted messages)
 *              - own messages in that range that are not gaps
 *
 * Reads: the `roomUserState` row and the room doc the caller already holds,
 * plus (only while something is unread) the `messageGaps` rows above the read
 * position and one `mentionInbox` probe. A room read to the end costs nothing
 * more than those two docs.
 *
 * Falls back to the capped message scan (the old `unreadForRoom`) when the
 * arithmetic cannot be exact: own messages overflowed the 8-run budget, the
 * cursor is older than the gap horizon (deletes of older messages log no gap),
 * or 100 or more gaps sit above the cursor (the gap read is capped).
 */

/** Gap rows read before the arithmetic gives up and scans. */
const GAP_READ_CAP = 100;

export type Unread = { count: number; capped: boolean; hasMention: boolean };

const NONE: Unread = { count: 0, capped: false, hasMention: false };

/**
 * What the viewer has unread in [room]: the room's messages (exact arithmetic
 * below) plus their own unread whispers (`state.whisperUnread`, kept on the
 * state row already in hand: 0 extra reads). A whisper never moves the room's
 * sequence, so the two never overlap. The badge total follows from this.
 */
export async function roomUnread(
  ctx: any,
  room: any,
  state: any,
  now: number = Date.now(),
): Promise<Unread> {
  const pub = await publicRoomUnread(ctx, room, state, now);
  // A device on a build that cannot draw whispers counts none (free: the
  // flag rides on the session the auth wrapper already read).
  const w: number = callerDrawsWhispers(ctx) ? state.whisperUnread ?? 0 : 0;
  if (w <= 0) return pub;
  const raw = pub.count + w;
  const count = Math.min(raw, UNREAD_CAP);
  let hasMention = pub.hasMention;
  if (!hasMention) {
    // A whisper can name the viewer too: the inbox only holds rows for the list.
    const mention = await ctx.db
      .query("mentionInbox")
      .withIndex("by_user_room", (q: any) =>
        q
          .eq("userId", state.userId)
          .eq("roomId", room._id)
          .gt("createdAt", state.readAt ?? 0),
      )
      .first();
    hasMention = mention !== null;
  }
  return { count, capped: pub.capped || raw > UNREAD_CAP, hasMention };
}

async function publicRoomUnread(
  ctx: any,
  room: any,
  state: any,
  now: number,
): Promise<Unread> {
  const lastSeq: number = room.lastSeq ?? 0;
  const readSeq: number = state.readSeq ?? 0;
  const R = lastSeq - readSeq;
  if (R <= 0) return NONE;

  const cursor: number = state.readAt ?? room.createdAt ?? 0;
  if (state.ownOverflow === true || cursor < now - GAP_HORIZON_MS) {
    return await scan(ctx, room, state);
  }

  const gaps: { seq: number }[] = await ctx.db
    .query("messageGaps")
    .withIndex("by_room_seq", (q: any) =>
      q.eq("roomId", room._id).gt("seq", readSeq).lte("seq", lastSeq),
    )
    .take(GAP_READ_CAP);
  if (gaps.length >= GAP_READ_CAP) return await scan(ctx, room, state);

  // Own messages above the cursor, minus the ones that were since deleted
  // (those are already counted as gaps).
  let own = 0;
  for (const run of state.ownRuns ?? []) {
    const from = Math.max(run.from, readSeq + 1);
    const to = Math.min(run.to, lastSeq);
    if (to >= from) own += to - from + 1;
  }
  if (own > 0) {
    for (const g of gaps) {
      for (const run of state.ownRuns ?? []) {
        if (g.seq >= run.from && g.seq <= run.to) {
          own--;
          break;
        }
      }
    }
  }
  const raw = R - gaps.length - own;
  const count = Math.max(0, Math.min(raw, UNREAD_CAP));
  const capped = raw > UNREAD_CAP;
  if (count === 0) return NONE;

  // Instant @everyone: the room doc already says which seq it was and who
  // sent it. Not mine, and above my read position (and not inside my runs).
  const es: number | undefined = room.lastEveryoneSeq;
  if (
    es !== undefined &&
    es > readSeq &&
    es <= lastSeq &&
    room.lastEveryoneBy !== state.userId &&
    !(state.ownRuns ?? []).some((r: any) => es >= r.from && es <= r.to) &&
    // A deleted @everyone message is a gap row, and the gaps above the read
    // position are already in hand: no stale marker, no extra read.
    !gaps.some((g) => g.seq === es)
  ) {
    return { count, capped, hasMention: true };
  }

  const mention = await ctx.db
    .query("mentionInbox")
    .withIndex("by_user_room", (q: any) =>
      q
        .eq("userId", state.userId)
        .eq("roomId", room._id)
        .gt("createdAt", state.readAt ?? 0),
    )
    .first();
  return { count, capped, hasMention: mention !== null };
}

async function scan(ctx: any, room: any, state: any): Promise<Unread> {
  const r = await unreadForRoom(
    ctx,
    room._id,
    state.userId,
    state.readAt,
    room.lastMessageTime,
  );
  return { count: r.count, capped: r.capped, hasMention: r.hasMention };
}
