import { v } from "convex/values";
import type { Doc, Id } from "./_generated/dataModel";
import type { QueryCtx } from "./_generated/server";
import { ACCOUNT_CHILD } from "./childGuard";
import { mutation, query } from "./functions";
import { isTombstoned } from "./deletionCore";

/**
 * Turning a DM end-to-end encrypted (docs/design/e2ee.html 18, decision
 * 2026-12-06: no forced minimum version).
 *
 * Rule: a room goes E2EE only when EVERY live device of EVERY member has a
 * registered, unrevoked `e2eeDevices` row AND holds a leaf in the room's active
 * MLS group. Until then it stays plaintext exactly as today. After the flip it
 * never goes back; a member who later signs in on a build without keys simply
 * sees "update to read" placeholders (`e2eeRead.shapeForReader`).
 *
 * "Live device" is read from `sessions` the way `e2eeCore.onSessionEnded` ends
 * one: a device is the `deviceId` of a session with `revokedAt` unset. The
 * device's E2EE row is live while `e2eeDevices.revokedAt` is unset (rule E2
 * keeps the two in step).
 *
 * Cost (one-shot calls, never subscribe): `dmEligibility` reads the room, 2
 * roster rows, per member 1 users row + 1 range of live sessions + 1 range of
 * live e2ee devices, and 1 group probe: about 12 reads, 0 writes. `upgradeRoom`
 * adds 1 leaf range per member and 1 room patch (the only write). The room patch
 * re-runs the members' chat-list subscription once, which is the intent.
 */

export const E2EE_ROOM_ERR = {
  notEligible: "E2EE_NOT_ELIGIBLE",
  noGroup: "E2EE_NO_GROUP",
  leavesMissing: "E2EE_LEAVES_MISSING",
  notMember: "NOT_A_MEMBER",
  notFound: "E2EE_NOT_FOUND",
} as const;

/** Sessions and devices read per member; a user holds far fewer live ones. */
const MAX_LIVE_READ = 100;

export type EligibilityReason =
  | "not_dm"
  | "secret_or_vanish"
  | "system_room"
  | "child_account"
  | "too_many_members"
  | "unkeyed_devices";

interface Eligibility {
  eligible: boolean;
  alreadyE2ee: boolean;
  reason: EligibilityReason | null;
  /** Members (of this room) with a live device that has no keys, or no device at all. */
  waitingOn: Id<"users">[];
  /** The active group, when there is one. */
  group: Doc<"mlsGroups"> | null;
  /** Live keyed devices per member (for the leaf check). */
  keyed: Map<string, Id<"e2eeDevices">[]>;
}

/** Live deviceIds from sessions, and the live keyed e2ee devices, for one user. */
async function deviceState(ctx: QueryCtx, userId: Id<"users">) {
  const sessions = await ctx.db
    .query("sessions")
    .withIndex("by_user_live_seen", (q) => q.eq("userId", userId).eq("revokedAt", undefined))
    .take(MAX_LIVE_READ);
  const liveDeviceIds = new Set(sessions.map((s) => s.deviceId));
  const devices = await ctx.db
    .query("e2eeDevices")
    .withIndex("by_user_live", (q) => q.eq("userId", userId).eq("revokedAt", undefined))
    .take(MAX_LIVE_READ);
  const byDeviceId = new Map(devices.map((d) => [d.deviceId, d._id] as const));
  let missing = liveDeviceIds.size === 0; // never signed in anywhere: nobody to encrypt to
  const keyed: Id<"e2eeDevices">[] = [];
  for (const id of liveDeviceIds) {
    const k = byDeviceId.get(id);
    if (k) keyed.push(k);
    else missing = true;
  }
  if (keyed.length === 0) missing = true;
  return { missing, keyed };
}

async function eligibilityOf(
  ctx: QueryCtx,
  userId: Id<"users">,
  roomId: Id<"rooms">,
): Promise<Eligibility> {
  const none = (reason: EligibilityReason | null, extra: Partial<Eligibility> = {}): Eligibility => ({
    eligible: false,
    alreadyE2ee: false,
    reason,
    waitingOn: [],
    group: null,
    keyed: new Map(),
    ...extra,
  });
  const room = await ctx.db.get(roomId);
  if (!room || isTombstoned(room)) throw new Error(E2EE_ROOM_ERR.notFound);
  const roster = await ctx.db
    .query("roomMembers")
    .withIndex("by_room_user", (q) => q.eq("roomId", roomId))
    .take(3);
  if (!roster.some((m) => m.userId === userId)) throw new Error(E2EE_ROOM_ERR.notMember);
  if (room.e2ee === 1) return none(null, { eligible: true, alreadyE2ee: true });
  if (room.system !== undefined) return none("system_room");
  if (!room.name.startsWith("dm:")) return none("not_dm");
  if (roster.length > 2) return none("too_many_members");
  if (room.type === "secret" || room.vanishMode === true || (room.messageLifetime ?? 0) > 0) {
    return none("secret_or_vanish");
  }
  // The server-side child filter and the guardian relay cannot read ciphertext;
  // the replacement (a client filter, design 15) is not shipped, so a room with
  // a child account stays plaintext for now.
  for (const m of roster) {
    const u = await ctx.db.get(m.userId);
    if (u?.accountType === ACCOUNT_CHILD) return none("child_account");
  }
  const waitingOn: Id<"users">[] = [];
  const keyed = new Map<string, Id<"e2eeDevices">[]>();
  for (const m of roster) {
    const s = await deviceState(ctx, m.userId);
    keyed.set(m.userId, s.keyed);
    if (s.missing) waitingOn.push(m.userId);
  }
  const group = await ctx.db
    .query("mlsGroups")
    .withIndex("by_room_status", (q) => q.eq("roomId", roomId).eq("status", "active"))
    .first();
  return {
    eligible: waitingOn.length === 0,
    alreadyE2ee: false,
    reason: waitingOn.length === 0 ? null : "unkeyed_devices",
    waitingOn,
    group,
    keyed,
  };
}

/**
 * Whether a DM can go end-to-end encrypted now. One-shot: call it when the chat
 * opens and after a member's keys change, do not subscribe. `waitingOn` names
 * the room's own members who still need an update ("Waiting for Mert to
 * update"); `hasGroup` says whether the MLS group exists yet.
 */
export const dmEligibility = query({
  args: { roomId: v.id("rooms") },
  handler: async (ctx, { userId, roomId }) => {
    const e = await eligibilityOf(ctx, userId, roomId);
    return {
      eligible: e.eligible,
      alreadyE2ee: e.alreadyE2ee,
      reason: e.reason,
      waitingOn: e.waitingOn,
      hasGroup: e.group !== null,
    };
  },
});

/**
 * Flip the room to E2EE, atomically. Requires the eligibility above, an active
 * group for the room, and a live (not pending-removal) leaf in it for every live
 * keyed device of both members; the client adds missing leaves with
 * `e2ee.commit` and retries. Idempotent: an encrypted room answers
 * `{ already: true }`. Serializable with `messages.send`: a plaintext send that
 * raced the flip retries, sees `rooms.e2ee` and is refused.
 */
export const upgradeRoom = mutation({
  args: { roomId: v.id("rooms") },
  handler: async (ctx, { userId, roomId }) => {
    const e = await eligibilityOf(ctx, userId, roomId);
    if (e.alreadyE2ee) return { already: true as const };
    if (!e.eligible) throw new Error(E2EE_ROOM_ERR.notEligible);
    const group = e.group;
    if (!group) throw new Error(E2EE_ROOM_ERR.noGroup);
    for (const [memberId, devices] of e.keyed) {
      const leaves = await ctx.db
        .query("mlsLeaves")
        .withIndex("by_user", (q) => q.eq("userId", memberId as Id<"users">).eq("groupId", group._id))
        .take(MAX_LIVE_READ);
      const held = new Set(leaves.filter((l) => !l.removalPending).map((l) => l.deviceKeyId));
      if (devices.some((d) => !held.has(d))) throw new Error(E2EE_ROOM_ERR.leavesMissing);
    }
    await ctx.db.patch(roomId, { e2ee: 1, e2eeAt: Date.now() });
    return { already: false as const, groupId: group._id, epoch: group.epoch };
  },
});
