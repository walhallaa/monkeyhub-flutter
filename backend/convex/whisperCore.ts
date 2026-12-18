import { stateOf } from "./roomState";

/**
 * Whispers: group messages only some members can see
 * (docs/design/whispers.html). This is the leaf every other module imports, so
 * it imports no message, room or notification module.
 *
 * ## The one gate
 *
 * [canSeeMessage] is pure and needs no reads: a message with no `whisperTo` is
 * everyone's; a whisper is its author's and the people on its list. EVERY
 * public function that returns a message, part of one, or something derived
 * from one calls it. `whisperGate.test.ts` scans the backend and fails on a
 * public reader of `messages` that neither calls it nor is on its allowlist.
 *
 * ## What a whisper never touches
 *
 * No room `seq` (so room-wide unread arithmetic never counts it), no
 * `galleryBucket` / `hasLink` (so no media tab or count holds it), no `rooms`
 * patch (`lastMessage*`, `alertBurstAt`, `lastEveryone*` stay put). Instead each
 * person on the list gets `roomUserState.whisperUnread += 1` and `whisperLast`,
 * and the author gets `whisperLast`: k + 1 small patches, k <= 32.
 *
 * ## Errors
 *
 * Plain `throw new Error(code)`, the house convention. The ones that name
 * people carry ids after a colon (`WHISPER_NOT_READY:<id>,<id>`); the app
 * splits at `:`.
 */

/** Most people (not counting the sender) one whisper may name. */
export const MAX_WHISPER_RECIPIENTS = 32;
/** A group needs at least this many members for a whisper to mean anything. */
export const MIN_WHISPER_ROOM_MEMBERS = 3;
/**
 * A device counts for readiness when its live session was seen this recently.
 * Short on purpose: every reinstall is a new device id, and a session nobody
 * signs out of lives 90 days, so a long window left nearly everyone unpickable
 * behind phones they no longer use (Dec 2026). Sessions are touched daily.
 */
export const WHISPER_READY_WINDOW_MS = 7 * 24 * 60 * 60 * 1000;
/** Live sessions read per person when judging readiness. */
export const WHISPER_DEVICE_READ_CAP = 25;
/** Rows read when a whisper pointer has to be recomputed after a delete. */
export const WHISPER_RECOMPUTE_SCAN = 50;

export const ERR_WHISPER_NOT_ALLOWED = "WHISPER_NOT_ALLOWED";
export const ERR_WHISPER_TOO_MANY = "WHISPER_TOO_MANY";
export const ERR_WHISPER_NOT_MEMBER = "WHISPER_NOT_MEMBER";
export const ERR_WHISPER_BLOCKED = "WHISPER_BLOCKED";
export const ERR_WHISPER_NOT_READY = "WHISPER_NOT_READY";
export const ERR_WHISPER_REPLY_PUBLIC = "WHISPER_REPLY_PUBLIC";
export const ERR_WHISPER_REPLY_WIDENS = "WHISPER_REPLY_WIDENS";
export const ERR_WHISPER_NO_EVERYONE = "WHISPER_NO_EVERYONE";
export const ERR_WHISPER_NO_PIN = "WHISPER_NO_PIN";
export const ERR_WHISPER_NO_FORWARD = "WHISPER_NO_FORWARD";
export const ERR_WHISPER_E2EE = "WHISPER_E2EE";

/** Whether [msg] is a whisper (carries a list). */
export function isWhisper(msg: any): boolean {
  return Array.isArray(msg?.whisperTo);
}

/**
 * THE gate. True when [viewerId] may see [msg]: it is not a whisper, or the
 * viewer wrote it, or the viewer is on its list. A missing viewer sees no
 * whisper. Pure: no reads.
 */
export function canSeeMessage(viewerId: any, msg: any): boolean {
  const list = msg?.whisperTo;
  if (!Array.isArray(list)) return true;
  if (!viewerId) return false;
  const me = viewerId.toString();
  if (msg.userId?.toString() === me) return true;
  for (const id of list) if (id.toString() === me) return true;
  return false;
}

/** The author and everyone on the list, as strings: who a whisper's ticks and "seen by" are about. */
export function whisperAudience(msg: any): string[] {
  if (!isWhisper(msg)) return [];
  return [msg.userId.toString(), ...msg.whisperTo.map((id: any) => id.toString())];
}

/** Whether [room] is something whispers can ever exist in (not a DM, encrypted or system room). */
function roomTakesWhispers(room: any): boolean {
  if (!room) return false;
  if (typeof room.name === "string" && room.name.startsWith("dm:")) return false;
  if (room.e2ee === 1) return false;
  if (room.system !== undefined) return false;
  return true;
}

/**
 * The room's whisper setting, resolved: false for DMs, encrypted rooms and
 * system rooms; otherwise the admin's switch, which when unset is on for
 * private groups and off for public (Discover) ones (D8).
 */
export function whispersAllowedFor(room: any): boolean {
  if (!roomTakesWhispers(room)) return false;
  if (room.whispers === "on") return true;
  if (room.whispers === "off") return false;
  return room.isPrivate === true;
}

/** Ids as unique strings, in first-seen order. */
function uniqueIds(ids: any[]): any[] {
  const seen = new Set<string>();
  const out: any[] = [];
  for (const id of ids) {
    const k = id.toString();
    if (seen.has(k)) continue;
    seen.add(k);
    out.push(id);
  }
  return out;
}

/** [ids] sorted by their string form (the stored order of `whisperTo`). */
export function sortedIds(ids: any[]): any[] {
  return [...ids].sort((a, b) => {
    const x = a.toString();
    const y = b.toString();
    return x < y ? -1 : x > y ? 1 : 0;
  });
}

function failWith(code: string, ids: any[]): never {
  throw new Error(`${code}:${ids.map((i) => i.toString()).join(",")}`);
}

// ── Readiness ───────────────────────────────────────────────────────────────

/**
 * Who of [userIds] can receive a whisper: at least one active device, and
 * every active device `whisperReady`. A device is active when it holds a live
 * session seen within [WHISPER_READY_WINDOW_MS]; one with no `userDevices`
 * row never said it draws whispers, so it counts as not ready. The server
 * tracks no app versions, which is why readiness is its own flag (an old build
 * never sets it).
 *
 * A device idle past the window is not asked about: if it comes back on an
 * old build it shows a whisper meant for its owner as a plain bubble, to
 * someone on the list anyway, and the server refuses a public reply to it.
 *
 * Reads per person: one bounded session range (newest first), then one point
 * read per distinct active device, typically one to three.
 */
export async function readinessOf(
  ctx: any,
  userIds: any[],
  now: number = Date.now(),
): Promise<Map<string, boolean>> {
  const out = new Map<string, boolean>();
  await Promise.all(
    userIds.map(async (userId) => {
      const sessions = await ctx.db
        .query("sessions")
        .withIndex("by_user_live_seen", (q: any) =>
          q
            .eq("userId", userId)
            .eq("revokedAt", undefined)
            .gte("lastSeenAt", now - WHISPER_READY_WINDOW_MS),
        )
        .order("desc")
        .take(WHISPER_DEVICE_READ_CAP);
      const active = [...new Set<string>(sessions.map((s: any) => s.deviceId))];
      if (active.length === 0) {
        out.set(userId.toString(), false);
        return;
      }
      const rows = await Promise.all(
        active.map((deviceId) =>
          ctx.db
            .query("userDevices")
            .withIndex("by_user_device", (q: any) => q.eq("userId", userId).eq("deviceId", deviceId))
            .first(),
        ),
      );
      out.set(userId.toString(), rows.every((d: any) => d?.whisperReady === true));
    }),
  );
  return out;
}

// ── The send guard ──────────────────────────────────────────────────────────

/**
 * The whisper guard for [sendCore] (doc 6.2). Returns the cleaned, sorted list
 * to store. Throws the contract's codes; never writes.
 *
 * [whisperTo] undefined is a public message and never reaches here, except
 * through [assertReplyStaysInside] for a reply to a whisper. A list that is
 * empty once duplicates and the sender are dropped is refused rather than sent
 * in public: the dangerous direction for a "whisper to nobody" is leaking.
 *
 * Reads: k roomMembers, 2k blocks, 2k readiness. No roster collect.
 */
export async function guardWhisper(
  ctx: any,
  a: {
    room: any;
    roomId: any;
    userId: any;
    whisperTo: any[];
    parent: any | null;
    mentionsEveryone: boolean | undefined;
    msgType: string;
  },
): Promise<any[]> {
  const { room, roomId, userId, parent } = a;
  if (room?.e2ee === 1) throw new Error(ERR_WHISPER_E2EE);
  if (
    !whispersAllowedFor(room) ||
    (room?.memberCount ?? 0) < MIN_WHISPER_ROOM_MEMBERS ||
    // Live location is a promise to track somebody for hours; never offered.
    a.msgType === "liveLocation"
  ) {
    throw new Error(ERR_WHISPER_NOT_ALLOWED);
  }
  if (a.mentionsEveryone === true) throw new Error(ERR_WHISPER_NO_EVERYONE);

  const me = userId.toString();
  const list = uniqueIds(a.whisperTo).filter((id) => id.toString() !== me);
  if (list.length === 0) throw new Error(ERR_WHISPER_NOT_ALLOWED);
  if (list.length > MAX_WHISPER_RECIPIENTS) throw new Error(ERR_WHISPER_TOO_MANY);

  // A reply to a whisper stays inside it: a non-empty subset of the parent's
  // audience (its list and its author), minus the sender. Never widened.
  if (parent && isWhisper(parent)) {
    const inside = new Set<string>(whisperAudience(parent));
    inside.delete(me);
    if (list.some((id) => !inside.has(id.toString()))) {
      throw new Error(ERR_WHISPER_REPLY_WIDENS);
    }
  }

  // Everyone named is a member right now.
  const memberRows = await Promise.all(
    list.map((id) =>
      ctx.db
        .query("roomMembers")
        .withIndex("by_room_user", (q: any) => q.eq("roomId", roomId).eq("userId", id))
        .first(),
    ),
  );
  const notMembers = list.filter((_, i) => !memberRows[i]);
  if (notMembers.length > 0) failWith(ERR_WHISPER_NOT_MEMBER, notMembers);

  // Nobody blocked in either direction.
  const blocks = await Promise.all(
    list.map(async (id) => {
      const [mine, theirs] = await Promise.all([
        ctx.db
          .query("blocks")
          .withIndex("by_pair", (q: any) => q.eq("userId", userId).eq("blockedUserId", id))
          .first(),
        ctx.db
          .query("blocks")
          .withIndex("by_pair", (q: any) => q.eq("userId", id).eq("blockedUserId", userId))
          .first(),
      ]);
      return mine !== null || theirs !== null;
    }),
  );
  const blocked = list.filter((_, i) => blocks[i]);
  if (blocked.length > 0) failWith(ERR_WHISPER_BLOCKED, blocked);

  // Everyone can draw a whisper on every device they use.
  const ready = await readinessOf(ctx, list);
  const notReady = list.filter((id) => ready.get(id.toString()) !== true);
  if (notReady.length > 0) failWith(ERR_WHISPER_NOT_READY, notReady);

  return sortedIds(list);
}

/**
 * A reply that names no list while its parent is a whisper the sender can see
 * would quote the whisper in public. Refused (an old or buggy client).
 */
export function assertReplyStaysInside(parent: any | null, whisperTo: any[] | undefined): void {
  if (parent && isWhisper(parent) && whisperTo === undefined) {
    throw new Error(ERR_WHISPER_REPLY_PUBLIC);
  }
}

// ── Per-viewer counters ─────────────────────────────────────────────────────

export type WhisperLast = { messageId: any; text: string; at: number; senderId: any };

/**
 * After a whisper insert: each person on the list gets `whisperUnread + 1` and
 * `whisperLast`, the author gets `whisperLast` only. k + 1 point patches on
 * rows that are the member's own, so no one outside the list re-runs.
 */
export async function noteWhisperSent(
  ctx: any,
  a: { roomId: any; msg: any; text: string },
): Promise<void> {
  const last: WhisperLast = {
    messageId: a.msg._id,
    text: a.text,
    at: a.msg.createdAt,
    senderId: a.msg.userId,
  };
  const ids = [a.msg.userId, ...a.msg.whisperTo];
  const states = await Promise.all(ids.map((id: any) => stateOf(ctx, a.roomId, id)));
  for (let i = 0; i < ids.length; i++) {
    const s = states[i];
    if (!s) continue;
    const isAuthor = i === 0;
    const newer = (s.whisperLast?.at ?? 0) <= last.at;
    const patch: Record<string, unknown> = {};
    if (!isAuthor) patch.whisperUnread = (s.whisperUnread ?? 0) + 1;
    if (newer) patch.whisperLast = last;
    if (Object.keys(patch).length > 0) await ctx.db.patch(s._id, patch);
  }
}

/**
 * Re-points [userId]'s `whisperLast` after the whisper it named changed or
 * went: the newest whisper they can still see among the room's last
 * [WHISPER_RECOMPUTE_SCAN] rows, or cleared. [textOf] makes the preview line
 * (`roomPreviewFor`, passed in to keep this module a leaf).
 */
export async function recomputeWhisperLast(
  ctx: any,
  state: any,
  textOf: (row: any) => string,
): Promise<void> {
  const rows = await ctx.db
    .query("messages")
    .withIndex("by_room_time", (q: any) => q.eq("roomId", state.roomId))
    .order("desc")
    .take(WHISPER_RECOMPUTE_SCAN);
  const next = rows.find((r: any) => isWhisper(r) && canSeeMessage(state.userId, r));
  await ctx.db.patch(state._id, {
    whisperLast: next
      ? { messageId: next._id, text: textOf(next), at: next.createdAt, senderId: next.userId }
      : undefined,
  });
}

/**
 * A whisper was removed: fix the author's and the list's pointers and unread.
 * `whisperLast` is recomputed only for people it named; `whisperUnread` goes
 * down by one for people who had not read up to the message (their read cursor
 * is before its time). Skips members whose state row is already gone.
 */
export async function noteWhisperRemoved(
  ctx: any,
  msg: any,
  textOf: (row: any) => string,
): Promise<void> {
  const ids = [msg.userId, ...msg.whisperTo];
  const states = await Promise.all(ids.map((id: any) => stateOf(ctx, msg.roomId, id)));
  for (let i = 0; i < ids.length; i++) {
    const s = states[i];
    if (!s) continue;
    const patch: Record<string, unknown> = {};
    if (i > 0 && (s.whisperUnread ?? 0) > 0 && (s.readAt ?? 0) < msg.createdAt) {
      const n = (s.whisperUnread ?? 0) - 1;
      patch.whisperUnread = n > 0 ? n : undefined;
    }
    if (Object.keys(patch).length > 0) await ctx.db.patch(s._id, patch);
    if (s.whisperLast?.messageId?.toString() === msg._id.toString()) {
      await recomputeWhisperLast(ctx, s, textOf);
    }
  }
}

/**
 * A whisper was edited: the previews that name it follow. Author and list, one
 * point read each; a patch only where the pointer is this message.
 */
export async function noteWhisperEdited(ctx: any, msg: any, text: string): Promise<void> {
  const ids = [msg.userId, ...msg.whisperTo];
  const states = await Promise.all(ids.map((id: any) => stateOf(ctx, msg.roomId, id)));
  for (const s of states) {
    if (!s || s.whisperLast?.messageId?.toString() !== msg._id.toString()) continue;
    await ctx.db.patch(s._id, { whisperLast: { ...s.whisperLast, text } });
  }
}
