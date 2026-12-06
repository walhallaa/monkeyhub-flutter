/**
 * E2EE server-side bookkeeping that is shared by hooks, deletion steps, the
 * merge and the public API (docs/design/e2ee.html sections 6 to 8).
 *
 * Pure of `dbHooks` on purpose: `dbHooks.ts` imports this file, so importing
 * `internalMutation` here would be a cycle. The scheduled jobs live in
 * `e2eeJobs.ts`.
 *
 * Rules this file enforces (section 7):
 *  - E2: a device lives exactly as long as a live session for (user, deviceId).
 *  - E3: a revoked device never loses a leaf; its leaves are flagged
 *    `removalPending` and stay until a member commits the removal.
 *  - the `pendingRemovals` counter on `mlsGroups` moves only through
 *    [applyLeafChange], which `dbHooks.ts` runs on every `mlsLeaves` write.
 */
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import type { MutationCtx } from "./_generated/server";

type DB = MutationCtx["db"];
type Scheduler = MutationCtx["scheduler"];

/** Leaves flagged per mutation when a device is revoked (R16: batches of 25). */
export const LEAF_FLAG_PAGE = 25;
/** Key packages a device may hold (non-last-resort), refilled below 20. */
export const KEY_PACKAGE_CAP = 100;
/** Welcomes a revoke deletes inline. */
export const WELCOME_INLINE = 50;
/** Rows per page when a group or user is torn down. */
export const TEARDOWN_PAGE = 100;

/** The slice of `deletionCore.Budget` the teardown helpers need. */
export interface BudgetLike {
  spent(): boolean;
  read(n?: number): void;
  write(n?: number): void;
}

/**
 * Writes one mutation may spend on revoking devices inline. A "sign out
 * everywhere" or an account deletion can end 50 to 100 sessions in one
 * transaction; without a shared budget each device would delete its 100 key
 * packages inline and the mutation would blow Convex's write limit. Beyond the
 * budget a device's cleanup moves to `e2eeJobs.finishRevoke` (R16).
 */
export const INLINE_REVOKE_WRITES = 400;

/** What a hook or job can hand the helpers. */
export interface Env {
  db: DB;
  scheduler?: Scheduler;
  /** Shared by every revoke in one mutation; absent means a fresh budget. */
  inline?: { left: number };
}

// ── Leaf counter (hook) ─────────────────────────────────────────────────────

/**
 * `mlsLeaves` insert / patch / delete -> `mlsGroups.pendingRemovals` (R8, R9).
 * One group read and, only when the flag moved, one patch. A group that is
 * already gone (teardown) is skipped.
 */
export async function applyLeafChange(db: DB, before: any, after: any): Promise<void> {
  const row = before ?? after;
  if (!row) return;
  const delta = (after?.removalPending ? 1 : 0) - (before?.removalPending ? 1 : 0);
  if (delta === 0) return;
  const group = await db.get(row.groupId as Id<"mlsGroups">);
  if (!group) return;
  await db.patch(group._id, { pendingRemovals: Math.max(0, group.pendingRemovals + delta) });
}

// ── Leaves ──────────────────────────────────────────────────────────────────

/**
 * A member left, was kicked or banned: flag every leaf that user holds in the
 * room's active group, in the caller's transaction. One probe when the room
 * has no group (every room before phase 1).
 */
export async function flagLeavesForRoomUser(
  db: DB,
  roomId: Id<"rooms">,
  userId: Id<"users">,
): Promise<number> {
  const group = await db
    .query("mlsGroups")
    .withIndex("by_room_status", (q) => q.eq("roomId", roomId).eq("status", "active"))
    .first();
  if (!group) return 0;
  const leaves = await db
    .query("mlsLeaves")
    .withIndex("by_user", (q) => q.eq("userId", userId).eq("groupId", group._id))
    .take(100);
  let flagged = 0;
  for (const l of leaves) {
    if (!l.removalPending) {
      await db.patch(l._id, { removalPending: true });
      flagged++;
    }
  }
  return flagged;
}

// ── Devices ─────────────────────────────────────────────────────────────────

/**
 * One bounded slice of a revoked device's cleanup, within [maxWrites]: delete
 * its key packages and welcomes (re-probed from the top; deleted rows leave the
 * range), then flag its leaves `removalPending` (rule E3: never delete them),
 * 25 at a time after the creation-time cursor [after]. A leaf flag costs two
 * writes (the leaf and the group counter, via the `mlsLeaves` hook). `more` says
 * a later slice is owed; `last` is the leaf cursor to continue from.
 */
export async function sweepRevokedDevice(
  db: DB,
  deviceKeyId: Id<"e2eeDevices">,
  after: number | undefined,
  maxWrites: number,
): Promise<{ used: number; more: boolean; last: number | undefined }> {
  let left = maxWrites;
  const done = (more: boolean, last: number | undefined) => ({ used: maxWrites - left, more, last });

  // Key packages: the first page each time; deleted rows leave the range.
  if (left <= 0) return done(true, after);
  const kpPage = Math.min(KEY_PACKAGE_CAP + 5, left);
  const kps = await db
    .query("e2eeKeyPackages")
    .withIndex("by_device", (q) => q.eq("deviceKeyId", deviceKeyId))
    .take(kpPage);
  for (const k of kps) await db.delete(k._id);
  left -= kps.length;
  if (kps.length === kpPage) return done(true, after);

  // Welcomes nobody picked up.
  if (left <= 0) return done(true, after);
  const wPage = Math.min(WELCOME_INLINE, left);
  const ws = await db
    .query("mlsWelcomes")
    .withIndex("by_target", (q) => q.eq("targetDeviceKeyId", deviceKeyId))
    .take(wPage);
  for (const w of ws) await db.delete(w._id);
  left -= ws.length;
  if (ws.length === wPage) return done(true, after);

  // Leaves: flagged, never deleted (E3). Two writes each (leaf + group counter).
  const n = Math.min(LEAF_FLAG_PAGE, Math.floor(left / 2));
  if (n <= 0) return done(true, after);
  const rows = await db
    .query("mlsLeaves")
    .withIndex("by_device", (q) =>
      after === undefined
        ? q.eq("deviceKeyId", deviceKeyId)
        : q.eq("deviceKeyId", deviceKeyId).gt("_creationTime", after),
    )
    .take(n);
  for (const r of rows) {
    if (!r.removalPending) {
      await db.patch(r._id, { removalPending: true });
      left -= 2;
    }
  }
  return done(rows.length === n, rows.length ? rows[rows.length - 1]._creationTime : after);
}

/**
 * Tombstone a live device (rule E3): stamp it revoked, then clean up inline
 * while the mutation's shared budget lasts, and hand the rest to a
 * self-rescheduling job (`e2eeJobs.finishRevoke`). Claims already refuse a
 * revoked device, so the packages need not vanish atomically with the stamp.
 */
export async function revokeDevice(env: Env, device: any, reason: string): Promise<void> {
  const { db } = env;
  if (device.revokedAt !== undefined) return;
  await db.patch(device._id, { revokedAt: Date.now(), revokedReason: reason });
  const budget = (env.inline ??= { left: INLINE_REVOKE_WRITES });
  const slice = await sweepRevokedDevice(db, device._id, undefined, budget.left);
  budget.left -= slice.used;
  if (slice.more && env.scheduler) {
    await env.scheduler.runAfter(0, internal.e2eeJobs.finishRevoke, {
      deviceKeyId: device._id,
      after: slice.last,
    });
  }
}

/**
 * Rule E2, in one place: a session ended. If no other live session holds
 * (userId, deviceId), the matching live device is revoked. Called from the
 * `sessions` write hook, deferred to the end of the mutation so a session that
 * is replaced on the same device (re-mint) leaves the device alone.
 */
export async function onSessionEnded(env: Env, userId: Id<"users">, deviceId: string): Promise<void> {
  const { db } = env;
  const live = await db
    .query("sessions")
    .withIndex("by_device", (q) => q.eq("deviceId", deviceId).eq("revokedAt", undefined))
    .take(20);
  if (live.some((s) => s.userId === userId)) return;
  const devices = await db
    .query("e2eeDevices")
    .withIndex("by_user_device", (q) => q.eq("userId", userId).eq("deviceId", deviceId))
    .take(10);
  for (const d of devices) {
    if (d.revokedAt === undefined) await revokeDevice(env, d, "session_ended");
  }
}

// ── Teardown (account deletion, merge, group delete) ────────────────────────

/** Deletes up to [page] rows of one range; true when the range is now empty. */
async function drain(
  b: BudgetLike,
  page: number,
  fetch: (n: number) => Promise<any[]>,
  each: (row: any) => Promise<void>,
): Promise<boolean> {
  for (;;) {
    if (b.spent()) return false;
    const rows = await fetch(page);
    b.read(Math.max(rows.length, 1));
    if (rows.length === 0) return true;
    for (const row of rows) {
      if (b.spent()) return false;
      await each(row);
      b.write();
    }
    if (rows.length < page) return true;
  }
}

/**
 * Everything under one device, then the device row: key packages, welcomes,
 * and its leaves (flagged `removalPending` and unlinked in the same patch, so
 * nothing dangles and the removal is still owed). True when the device is gone.
 */
export async function deleteDeviceDeep(
  db: DB,
  deviceId: Id<"e2eeDevices">,
  b: BudgetLike,
  page: number,
): Promise<boolean> {
  const steps: [(n: number) => Promise<any[]>, (row: any) => Promise<void>][] = [
    [
      (n) => db.query("e2eeKeyPackages").withIndex("by_device", (q) => q.eq("deviceKeyId", deviceId)).take(n),
      (r) => db.delete(r._id),
    ],
    [
      (n) => db.query("mlsWelcomes").withIndex("by_target", (q) => q.eq("targetDeviceKeyId", deviceId)).take(n),
      (r) => db.delete(r._id),
    ],
    [
      (n) => db.query("mlsLeaves").withIndex("by_device", (q) => q.eq("deviceKeyId", deviceId)).take(n),
      (r) => db.patch(r._id, { removalPending: true, deviceKeyId: undefined, userId: undefined }),
    ],
  ];
  for (const [fetch, each] of steps) {
    if (!(await drain(b, page, fetch, each))) return false;
  }
  if (await db.get(deviceId)) {
    await db.delete(deviceId);
    b.write();
  }
  return true;
}

/**
 * Account deletion / merge loser: flag and unlink every leaf the user holds,
 * then delete each device deeply. Idempotent; true when nothing is left.
 * (`e2eeAccounts` and `e2eeHistoryKeys` are plain cascades handled elsewhere.)
 */
export async function retireUserE2ee(
  db: DB,
  userId: Id<"users">,
  b: BudgetLike,
  page: number,
): Promise<boolean> {
  const leavesDone = await drain(
    b,
    page,
    (n) => db.query("mlsLeaves").withIndex("by_user", (q) => q.eq("userId", userId)).take(n),
    (r) => db.patch(r._id, { removalPending: true, deviceKeyId: undefined, userId: undefined }),
  );
  if (!leavesDone) return false;
  for (;;) {
    if (b.spent()) return false;
    const devices = await db
      .query("e2eeDevices")
      .withIndex("by_user_device", (q) => q.eq("userId", userId))
      .take(1);
    b.read();
    if (devices.length === 0) return true;
    if (!(await deleteDeviceDeep(db, devices[0]._id, b, page))) return false;
  }
}

/**
 * Delete a group's children (commits, leaves, welcomes, history keys), then the
 * group row. Idempotent. True when the group row is gone.
 */
export async function purgeMlsGroup(
  db: DB,
  groupId: Id<"mlsGroups">,
  b: BudgetLike,
  page: number,
): Promise<boolean> {
  const ranges: ((n: number) => Promise<any[]>)[] = [
    (n) => db.query("mlsCommits").withIndex("by_group_epoch", (q) => q.eq("groupId", groupId)).take(n),
    (n) => db.query("mlsLeaves").withIndex("by_group", (q) => q.eq("groupId", groupId)).take(n),
    (n) => db.query("mlsWelcomes").withIndex("by_group", (q) => q.eq("groupId", groupId)).take(n),
    (n) => db.query("e2eeHistoryKeys").withIndex("by_group", (q) => q.eq("groupId", groupId)).take(n),
  ];
  for (const fetch of ranges) {
    if (!(await drain(b, page, fetch, (r) => db.delete(r._id)))) return false;
  }
  if (await db.get(groupId)) {
    await db.delete(groupId);
    b.write();
  }
  return true;
}

/**
 * Writes a request group may cost inside the request's delete. A deletion's
 * `social` step deletes up to a page of friendships in one transaction, so this
 * stays small; a request group is a handful of leaves, one or two commits and a
 * few welcomes, and anything bigger moves to `e2eeJobs.purgeGroup`.
 */
export const REQUEST_GROUP_INLINE_WRITES = 40;

/** A budget for work done inside a user-facing mutation. */
export function inlineBudget(maxWrites: number): BudgetLike {
  let w = 0;
  return {
    spent: () => w >= maxWrites,
    read: () => {},
    write: (n = 1) => {
      w += n;
    },
  };
}

/**
 * A friend request went away (declined, cancelled, deleted, a user deleted):
 * its group goes too. Small by construction (a request group has a handful of
 * devices and commits), so it is done inline; if it somehow is not finished,
 * the group is unlinked from the dead request (`requestId` cleared, `retired`)
 * so nothing dangles and `e2eeJobs.purgeGroup` finishes it in batches.
 */
export async function deleteRequestGroups(env: Env, requestId: Id<"friendships">): Promise<void> {
  const { db } = env;
  const groups = await db
    .query("mlsGroups")
    .withIndex("by_request", (q) => q.eq("requestId", requestId))
    .take(5);
  for (const g of groups) {
    const done = await purgeMlsGroup(db, g._id, inlineBudget(REQUEST_GROUP_INLINE_WRITES), 100);
    if (!done) {
      await db.patch(g._id, { requestId: undefined, status: "retired" });
      if (env.scheduler) await env.scheduler.runAfter(0, internal.e2eeJobs.purgeGroup, { groupId: g._id });
    }
  }
}

/**
 * The recovery phrase changed (rotation or reset): blobs wrapped under the old
 * phrase are dropped, because a spent phrase must not keep guarding the ASK.
 * The device that holds the ASK re-wraps under the new phrase right after.
 * 1 indexed read, at most 1 patch; nothing for users without an E2EE account.
 */
export async function clearPhraseBackup(db: DB, userId: Id<"users">): Promise<void> {
  const account = await db
    .query("e2eeAccounts")
    .withIndex("by_user", (q) => q.eq("userId", userId))
    .first();
  if (account && (account.phraseWrappedAsk !== undefined || account.phraseWrappedAk !== undefined)) {
    await db.patch(account._id, { phraseWrappedAsk: undefined, phraseWrappedAk: undefined });
  }
}
