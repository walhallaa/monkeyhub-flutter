import { v } from "convex/values";
import type { Doc, Id } from "./_generated/dataModel";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import { mutation, query } from "./functions";
import { KEY_PACKAGE_CAP, revokeDevice } from "./e2eeCore";
import { assertNotLocked, clearFailures, MAX_RECOVERY_FAILURES, noteFailure, recoveryKey, refusal } from "./rateLimit";

/**
 * The E2EE server API (docs/design/e2ee.html section 8). The server stores and
 * routes opaque bytes and enforces the ROSTER; it never holds a key and does no
 * MLS. Epoch serialization is the database's: every commit reads the group row,
 * so two concurrent commits conflict and exactly one wins; the other retries,
 * sees the new epoch and fails with E2EE_EPOCH_STALE.
 *
 * Identity comes from the auth wrapper (`userId` is injected and overwrites any
 * client value), never from an argument. Nothing here is wired into
 * `messages.send` or any client path yet (phase 0d is foundations only).
 *
 * Reference integrity (section 7) holds by construction: every row written here
 * is a `v.id` to a row read in the same transaction, children of a device or
 * group are removed by `e2eeCore` (revoke hook, deletion steps, group purge).
 *
 * Byte columns are `v.bytes()`; every input is size-capped below.
 */

// ── Caps ────────────────────────────────────────────────────────────────────
const MAX_ID = 128;
const MAX_PUBLIC = 2048; // signature or HPKE public key (X-Wing is 1216 B)
const MAX_CREDENTIAL = 4096;
const MAX_KEY_PACKAGE = 8192; // ~300 B classic, ~1.5 KB PQ
const MAX_PHRASE_BLOB = 4096;
const MAX_GROUP_INFO = 256 * 1024; // ~100 B per leaf, hundreds of leaves
const MAX_COMMIT = 256 * 1024;
const MAX_WELCOME = 128 * 1024;
const MAX_WRAPPED = 512;
const MAX_LEAVES = 200; // leaves added by one commit / group creation
const MAX_REMOVES = 200;
const MAX_WELCOMES_TAKEN = 25;
const MAX_COMMITS_FETCHED = 100;
const MAX_HISTORY_KEYS = 200;
const MAX_ACCOUNT_USERS = 25;
const MAX_DEVICES_PER_USER = 40;
const MAX_CLAIM_DEVICES = 100;
const MAX_GUARDIANS = 10;

export const E2EE_ERR = {
  noAccount: "E2EE_NO_ACCOUNT",
  accountExists: "E2EE_ACCOUNT_EXISTS",
  noSession: "E2EE_DEVICE_NO_LIVE_SESSION",
  tooBig: "E2EE_TOO_LARGE",
  forbidden: "E2EE_FORBIDDEN",
  notFound: "E2EE_NOT_FOUND",
  epochStale: "E2EE_EPOCH_STALE",
  badRequest: "E2EE_BAD_REQUEST",
  groupExists: "E2EE_GROUP_EXISTS",
  notOnRoster: "E2EE_NOT_ON_ROSTER",
  badPhrase: "E2EE_BAD_PHRASE",
  noPhrase: "E2EE_NO_PHRASE",
} as const;

function cap(b: ArrayBuffer, max: number): ArrayBuffer {
  if (b.byteLength === 0 || b.byteLength > max) throw new Error(E2EE_ERR.tooBig);
  return b;
}

function sameBytes(a: ArrayBuffer, b: ArrayBuffer): boolean {
  if (a.byteLength !== b.byteLength) return false;
  const x = new Uint8Array(a);
  const y = new Uint8Array(b);
  for (let i = 0; i < x.length; i++) if (x[i] !== y[i]) return false;
  return true;
}

const env = (ctx: MutationCtx) => ({ db: ctx.db, scheduler: ctx.scheduler });

// ── Eligibility (the roster, enforced by the server) ────────────────────────

/** Whether [userId] is on the roster that a group's parent defines. */
async function onRoster(
  ctx: QueryCtx,
  group: Doc<"mlsGroups">,
  userId: Id<"users">,
  cache?: Map<string, boolean>,
): Promise<boolean> {
  const key = `${group._id}:${userId}`;
  const hit = cache?.get(key);
  if (hit !== undefined) return hit;
  let ok = false;
  if (group.roomId) {
    const roomId = group.roomId;
    const m = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId).eq("userId", userId))
      .first();
    ok = m !== null;
  } else if (group.requestId) {
    const f = await ctx.db.get(group.requestId);
    if (f) ok = await partyOfRequest(ctx, f, userId);
  }
  cache?.set(key, ok);
  return ok;
}

/** A friend request's group: the two people, and a child's guardians. */
async function partyOfRequest(ctx: QueryCtx, f: Doc<"friendships">, userId: Id<"users">): Promise<boolean> {
  if (f.userId === userId || f.friendId === userId) return true;
  for (const child of [f.userId, f.friendId]) {
    const links = await ctx.db
      .query("guardianships")
      .withIndex("by_child", (q) => q.eq("childId", child))
      .take(MAX_GUARDIANS);
    if (links.some((l) => l.guardianId === userId)) return true;
  }
  return false;
}

/** The caller holds a leaf (live or pending) in the group, or is on its roster. */
async function assertGroupAccess(ctx: QueryCtx, group: Doc<"mlsGroups">, userId: Id<"users">): Promise<void> {
  const leaf = await ctx.db
    .query("mlsLeaves")
    .withIndex("by_user", (q) => q.eq("userId", userId).eq("groupId", group._id))
    .first();
  if (leaf) return;
  if (!(await onRoster(ctx, group, userId))) throw new Error(E2EE_ERR.forbidden);
}

/** [viewer] may see [target]'s keys: self, friend (any status), or a shared room. */
async function mayViewKeys(
  ctx: QueryCtx,
  viewer: Id<"users">,
  target: Id<"users">,
  roomId: Id<"rooms"> | undefined,
): Promise<boolean> {
  if (viewer === target) return true;
  if (roomId) {
    for (const u of [viewer, target]) {
      const m = await ctx.db
        .query("roomMembers")
        .withIndex("by_room_user", (q) => q.eq("roomId", roomId).eq("userId", u))
        .first();
      if (!m) return false;
    }
    return true;
  }
  for (const [a, b] of [
    [viewer, target],
    [target, viewer],
  ] as const) {
    const f = await ctx.db
      .query("friendships")
      .withIndex("by_pair", (q) => q.eq("userId", a).eq("friendId", b))
      .first();
    if (f && f.status !== "denied") return true;
  }
  return false;
}

/** The live device row for the caller's install, or throws. */
async function ownLiveDevice(
  ctx: QueryCtx,
  userId: Id<"users">,
  deviceKeyId: Id<"e2eeDevices">,
): Promise<Doc<"e2eeDevices">> {
  const d = await ctx.db.get(deviceKeyId);
  if (!d || d.userId !== userId || d.revokedAt !== undefined) throw new Error(E2EE_ERR.forbidden);
  return d;
}

// ── Account and devices ─────────────────────────────────────────────────────

/** The account signing key and its recovery blobs. Once per user. */
export const createAccount = mutation({
  args: {
    askPublic: v.bytes(),
    askVersion: v.optional(v.number()),
    phraseWrappedAk: v.optional(v.bytes()),
    phraseWrappedAsk: v.optional(v.bytes()),
  },
  handler: async (ctx, { userId, askPublic, askVersion, phraseWrappedAk, phraseWrappedAsk }) => {
    cap(askPublic, MAX_PUBLIC);
    if (phraseWrappedAk) cap(phraseWrappedAk, MAX_PHRASE_BLOB);
    if (phraseWrappedAsk) cap(phraseWrappedAsk, MAX_PHRASE_BLOB);
    const existing = await ctx.db
      .query("e2eeAccounts")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .first();
    if (existing) throw new Error(E2EE_ERR.accountExists);
    return await ctx.db.insert("e2eeAccounts", {
      userId,
      askPublic,
      askVersion: askVersion ?? 1,
      createdAt: Date.now(),
      ...(phraseWrappedAk ? { phraseWrappedAk } : {}),
      ...(phraseWrappedAsk ? { phraseWrappedAsk } : {}),
    });
  },
});

/** The caller's own recovery blobs (the phrase path of device link, 8.2). */
export const myAccount = query({
  args: {},
  handler: async (ctx, { userId }) => {
    const a = await ctx.db
      .query("e2eeAccounts")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .first();
    if (!a) return null;
    return {
      askPublic: a.askPublic,
      askVersion: a.askVersion,
      phraseWrappedAk: a.phraseWrappedAk ?? null,
      phraseWrappedAsk: a.phraseWrappedAsk ?? null,
    };
  },
});

/**
 * Store (or replace) the phrase-wrapped ASK and AK (e2ee.html 14). The wrap key
 * is derived on the device from the 12-word phrase; the server sees only the
 * AEAD blobs. To stop anyone with a session from planting a blob under a phrase
 * the owner does not hold, the caller proves it by sending the same
 * `recoveryKeyHash` the password reset uses, compared against the user row
 * (throttled on the recovery bucket, so it is no guessing oracle: a wrong hash
 * is a refusal, not a throw, so the failure count persists). Legacy freehand
 * phrases cannot derive a key and are refused client side.
 * Cost: 1 user read, 1 account read, 1 patch, 1 throttle read (+1 write on a miss).
 */
export const setPhraseBackup = mutation({
  args: {
    recoveryKeyHash: v.string(),
    wrappedAsk: v.bytes(),
    wrappedAk: v.optional(v.bytes()),
  },
  handler: async (ctx, { userId, recoveryKeyHash, wrappedAsk, wrappedAk }) => {
    cap(wrappedAsk, MAX_WRAPPED);
    if (wrappedAk) cap(wrappedAk, MAX_WRAPPED);
    const account = await ctx.db
      .query("e2eeAccounts")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .first();
    if (!account) throw new Error(E2EE_ERR.noAccount);
    const user = await ctx.db.get(userId);
    if (!user || !user.recoveryKeyHash) throw new Error(E2EE_ERR.noPhrase);
    const key = recoveryKey(userId);
    await assertNotLocked(ctx, key);
    if (user.recoveryKeyHash !== recoveryKeyHash) {
      await noteFailure(ctx, key, MAX_RECOVERY_FAILURES);
      return refusal(E2EE_ERR.badPhrase);
    }
    await clearFailures(ctx, key);
    await ctx.db.patch(account._id, {
      phraseWrappedAsk: wrappedAsk,
      phraseWrappedAk: wrappedAk,
    });
    return null;
  },
});

/**
 * "Reset encryption" (e2ee.html 14, last bullet): this account gets a NEW signing
 * key. Used when no device and no phrase can supply the old one. The old key's
 * phrase blobs are dropped, the version is bumped and `resetAt` stamped (the
 * record the safety-number notice will read), and every live device row of the
 * user is revoked (their credentials were signed by the old key). Each device
 * re-registers on its next start. Old messages on other devices are untouched.
 * Cost: 1 account read, 1 patch, 1 device-range read (at most 40), and per live
 * device a revoke (a patch plus cleanup under the shared inline budget; the rest
 * spills to e2eeJobs.finishRevoke). Rare: once per account, by hand.
 */
export const resetAccount = mutation({
  args: { askPublic: v.bytes() },
  handler: async (ctx, { userId, askPublic }) => {
    cap(askPublic, MAX_PUBLIC);
    const account = await ctx.db
      .query("e2eeAccounts")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .first();
    if (!account) throw new Error(E2EE_ERR.noAccount);
    await ctx.db.patch(account._id, {
      askPublic,
      askVersion: account.askVersion + 1,
      resetAt: Date.now(),
      phraseWrappedAsk: undefined,
      phraseWrappedAk: undefined,
    });
    const devices = await ctx.db
      .query("e2eeDevices")
      .withIndex("by_user_live", (q) => q.eq("userId", userId).eq("revokedAt", undefined))
      .take(MAX_DEVICES_PER_USER);
    for (const d of devices) await revokeDevice(env(ctx), d, "ask_reset");
    return { askVersion: account.askVersion + 1 };
  },
});

const keyPackageArg = v.object({ kp: v.bytes(), lastResort: v.optional(v.boolean()) });

/**
 * Register this install's device, or refill its key packages. 1 account read,
 * 1 session probe, 1 device probe, then up to 100 package writes. Must match a
 * live session for (userId, deviceId): rule E2 (the device lives and dies with
 * its session). A changed signing key replaces the old device (revoke, new row).
 */
export const registerDevice = mutation({
  args: {
    deviceId: v.string(),
    sigPublic: v.bytes(),
    hpkePublic: v.bytes(),
    credential: v.bytes(),
    platform: v.string(),
    keyPackages: v.array(keyPackageArg),
  },
  handler: async (ctx, { userId, deviceId, sigPublic, hpkePublic, credential, platform, keyPackages }) => {
    if (deviceId.length === 0 || deviceId.length > MAX_ID || platform.length > 32) {
      throw new Error(E2EE_ERR.badRequest);
    }
    cap(sigPublic, MAX_PUBLIC);
    cap(hpkePublic, MAX_PUBLIC);
    cap(credential, MAX_CREDENTIAL);
    if (keyPackages.length > KEY_PACKAGE_CAP + 1) throw new Error(E2EE_ERR.tooBig);
    for (const k of keyPackages) cap(k.kp, MAX_KEY_PACKAGE);

    const account = await ctx.db
      .query("e2eeAccounts")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .first();
    if (!account) throw new Error(E2EE_ERR.noAccount);

    const live = await ctx.db
      .query("sessions")
      .withIndex("by_device", (q) => q.eq("deviceId", deviceId).eq("revokedAt", undefined))
      .take(20);
    if (!live.some((s) => s.userId === userId)) throw new Error(E2EE_ERR.noSession);

    const rows = await ctx.db
      .query("e2eeDevices")
      .withIndex("by_user_device", (q) => q.eq("userId", userId).eq("deviceId", deviceId))
      .take(10);
    let device = rows.find((d) => d.revokedAt === undefined) ?? null;
    if (device && !sameBytes(device.sigPublic, sigPublic)) {
      await revokeDevice(env(ctx), device, "replaced");
      device = null;
    }
    const deviceKeyId =
      device?._id ??
      (await ctx.db.insert("e2eeDevices", {
        userId,
        deviceId,
        sigPublic,
        hpkePublic,
        credential,
        platform,
        createdAt: Date.now(),
      }));

    // Existing packages: how many regular ones, and whether a last resort exists.
    const have = device
      ? await ctx.db
          .query("e2eeKeyPackages")
          .withIndex("by_device", (q) => q.eq("deviceKeyId", deviceKeyId))
          .take(KEY_PACKAGE_CAP + 2)
      : [];
    let regular = have.filter((k) => !k.lastResort).length;
    let hasLastResort = have.some((k) => k.lastResort);
    let added = 0;
    for (const k of keyPackages) {
      if (k.lastResort) {
        if (hasLastResort) continue;
        hasLastResort = true;
      } else {
        if (regular >= KEY_PACKAGE_CAP) continue;
        regular++;
      }
      await ctx.db.insert("e2eeKeyPackages", { deviceKeyId, kp: k.kp, lastResort: k.lastResort === true });
      added++;
    }
    return { deviceKeyId, created: device === null, added, remaining: regular };
  },
});

/** How many claimable packages this install has left (the client refills below 20). */
export const keyPackageStatus = query({
  args: { deviceId: v.string() },
  handler: async (ctx, { userId, deviceId }) => {
    const rows = await ctx.db
      .query("e2eeDevices")
      .withIndex("by_user_device", (q) => q.eq("userId", userId).eq("deviceId", deviceId))
      .take(10);
    const d = rows.find((r) => r.revokedAt === undefined);
    if (!d) return null;
    const kps = await ctx.db
      .query("e2eeKeyPackages")
      .withIndex("by_device", (q) => q.eq("deviceKeyId", d._id))
      .take(KEY_PACKAGE_CAP + 2);
    return { deviceKeyId: d._id, remaining: kps.filter((k) => !k.lastResort).length, hasLastResort: kps.some((k) => k.lastResort) };
  },
});

/**
 * ASK and live device credentials for a set of people, so a client can verify
 * every credential against the pinned ASK. Capped (25 people, 40 devices each).
 * `roomId` names the room whose roster justifies the lookup; without it the
 * target must be a friend or a pending request.
 */
export const getAccountKeys = query({
  args: { userIds: v.array(v.id("users")), roomId: v.optional(v.id("rooms")) },
  handler: async (ctx, { userId, userIds, roomId }) => {
    if (userIds.length > MAX_ACCOUNT_USERS) throw new Error(E2EE_ERR.tooBig);
    const out: any[] = [];
    for (const target of new Set(userIds)) {
      if (!(await mayViewKeys(ctx, userId, target, roomId))) {
        out.push({ userId: target, forbidden: true });
        continue;
      }
      const account = await ctx.db
        .query("e2eeAccounts")
        .withIndex("by_user", (q) => q.eq("userId", target))
        .first();
      const devices = account
        ? await ctx.db
            .query("e2eeDevices")
            .withIndex("by_user_live", (q) => q.eq("userId", target).eq("revokedAt", undefined))
            .take(MAX_DEVICES_PER_USER)
        : [];
      out.push({
        userId: target,
        askPublic: account?.askPublic ?? null,
        askVersion: account?.askVersion ?? null,
        devices: devices.map((d) => ({
          deviceKeyId: d._id,
          deviceId: d.deviceId,
          sigPublic: d.sigPublic,
          hpkePublic: d.hpkePublic,
          credential: d.credential,
          platform: d.platform,
        })),
      });
    }
    return out;
  },
});

/**
 * Claim one key package per target device: delete it and return it. Prefers a
 * regular package and NEVER deletes the last-resort one (returned as is when it
 * is all the device has). Per device: 1 device read and up to 2 package reads,
 * 1 delete. Targets must be people the caller may view (see getAccountKeys).
 */
export const claimKeyPackages = mutation({
  args: { deviceKeyIds: v.array(v.id("e2eeDevices")), roomId: v.optional(v.id("rooms")) },
  handler: async (ctx, { userId, deviceKeyIds, roomId }) => {
    if (deviceKeyIds.length > MAX_CLAIM_DEVICES) throw new Error(E2EE_ERR.tooBig);
    const allowed = new Map<string, boolean>();
    const out: any[] = [];
    for (const deviceKeyId of new Set(deviceKeyIds)) {
      const d = await ctx.db.get(deviceKeyId);
      if (!d || d.revokedAt !== undefined) {
        out.push({ deviceKeyId, status: "revoked" });
        continue;
      }
      let ok = allowed.get(d.userId);
      if (ok === undefined) {
        ok = await mayViewKeys(ctx, userId, d.userId, roomId);
        allowed.set(d.userId, ok);
      }
      if (!ok) {
        out.push({ deviceKeyId, status: "forbidden" });
        continue;
      }
      // Registration inserts regular packages first and at most one last resort,
      // so the first two rows always contain a regular package when one exists.
      const two = await ctx.db
        .query("e2eeKeyPackages")
        .withIndex("by_device", (q) => q.eq("deviceKeyId", deviceKeyId))
        .take(2);
      const pick = two.find((k) => !k.lastResort) ?? two[0];
      if (!pick) {
        out.push({ deviceKeyId, status: "none" });
        continue;
      }
      if (!pick.lastResort) await ctx.db.delete(pick._id);
      out.push({ deviceKeyId, status: pick.lastResort ? "lastResort" : "ok", kp: pick.kp });
    }
    return out;
  },
});

// ── Groups ──────────────────────────────────────────────────────────────────

const leafArg = v.object({ deviceKeyId: v.id("e2eeDevices"), leafIndex: v.number() });
const welcomeArg = v.object({ targetDeviceKeyId: v.id("e2eeDevices"), welcome: v.bytes() });

function checkLeafIndex(i: number): void {
  if (!Number.isInteger(i) || i < 0 || i > 1_000_000) throw new Error(E2EE_ERR.badRequest);
}

/**
 * Validate and insert leaves for [group]: each device live and on the roster,
 * no duplicate leaf index, no device that already holds a live leaf there.
 */
async function addLeaves(
  ctx: MutationCtx,
  group: Doc<"mlsGroups">,
  leaves: { deviceKeyId: Id<"e2eeDevices">; leafIndex: number }[],
  seenIndexes: Set<number>,
): Promise<Map<string, Doc<"e2eeDevices">>> {
  if (leaves.length > MAX_LEAVES) throw new Error(E2EE_ERR.tooBig);
  const rosterCache = new Map<string, boolean>();
  const userLeaves = new Map<string, Doc<"mlsLeaves">[]>();
  const devices = new Map<string, Doc<"e2eeDevices">>();
  for (const l of leaves) {
    checkLeafIndex(l.leafIndex);
    if (seenIndexes.has(l.leafIndex) || devices.has(l.deviceKeyId)) throw new Error(E2EE_ERR.badRequest);
    seenIndexes.add(l.leafIndex);
    const d = await ctx.db.get(l.deviceKeyId);
    if (!d || d.revokedAt !== undefined) throw new Error(E2EE_ERR.badRequest);
    if (!(await onRoster(ctx, group, d.userId, rosterCache))) throw new Error(E2EE_ERR.notOnRoster);
    let held = userLeaves.get(d.userId);
    if (!held) {
      held = await ctx.db
        .query("mlsLeaves")
        .withIndex("by_user", (q) => q.eq("userId", d.userId).eq("groupId", group._id))
        .take(MAX_DEVICES_PER_USER * 2);
      userLeaves.set(d.userId, held);
    }
    if (held.some((h) => h.deviceKeyId === d._id && !h.removalPending)) throw new Error(E2EE_ERR.badRequest);
    const taken = await ctx.db
      .query("mlsLeaves")
      .withIndex("by_group", (q) => q.eq("groupId", group._id).eq("leafIndex", l.leafIndex))
      .first();
    if (taken) throw new Error(E2EE_ERR.badRequest);
    devices.set(l.deviceKeyId, d);
  }
  for (const l of leaves) {
    const d = devices.get(l.deviceKeyId)!;
    await ctx.db.insert("mlsLeaves", {
      groupId: group._id,
      deviceKeyId: d._id,
      userId: d.userId,
      leafIndex: l.leafIndex,
      removalPending: false,
    });
  }
  return devices;
}

async function insertWelcomes(
  ctx: MutationCtx,
  groupId: Id<"mlsGroups">,
  welcomes: { targetDeviceKeyId: Id<"e2eeDevices">; welcome: ArrayBuffer }[],
  allowed: Map<string, Doc<"e2eeDevices">>,
  senderDeviceKeyId: Id<"e2eeDevices">,
): Promise<void> {
  const seen = new Set<string>();
  const now = Date.now();
  for (const w of welcomes) {
    cap(w.welcome, MAX_WELCOME);
    // A welcome goes only to a device this same commit just added.
    if (!allowed.has(w.targetDeviceKeyId) || w.targetDeviceKeyId === senderDeviceKeyId || seen.has(w.targetDeviceKeyId)) {
      throw new Error(E2EE_ERR.badRequest);
    }
    seen.add(w.targetDeviceKeyId);
    await ctx.db.insert("mlsWelcomes", {
      targetDeviceKeyId: w.targetDeviceKeyId,
      groupId,
      welcome: w.welcome,
      createdAt: now,
    });
  }
}

/**
 * Create the MLS group for a room or a friend request, with its first commit,
 * GroupInfo, leaves and welcomes in one mutation. The caller must be a member
 * of the room (or a party of the request), and every leaf's user must be on the
 * roster. With a commit the group starts at epoch 1; without one (a room of one,
 * Saved Messages) at epoch 0. `senderDeviceKeyId` is the caller's own device and
 * must be among the leaves.
 */
export const createGroup = mutation({
  args: {
    roomId: v.optional(v.id("rooms")),
    requestId: v.optional(v.id("friendships")),
    suite: v.number(),
    senderDeviceKeyId: v.id("e2eeDevices"),
    groupInfo: v.bytes(),
    commit: v.optional(v.bytes()),
    leaves: v.array(leafArg),
    welcomes: v.array(welcomeArg),
    // Group reset (design 8.9): the room's current active group, which this call retires
    // in the same transaction. Must name the active group exactly; rooms only.
    replaces: v.optional(v.id("mlsGroups")),
  },
  handler: async (ctx, a) => {
    const { userId, roomId, requestId } = a;
    if ((roomId === undefined) === (requestId === undefined)) throw new Error(E2EE_ERR.badRequest);
    if (a.replaces !== undefined && !roomId) throw new Error(E2EE_ERR.badRequest);
    cap(a.groupInfo, MAX_GROUP_INFO);
    if (a.commit) cap(a.commit, MAX_COMMIT);
    if (a.leaves.length === 0) throw new Error(E2EE_ERR.badRequest);
    if (!a.commit && a.welcomes.length > 0) throw new Error(E2EE_ERR.badRequest);
    if (!Number.isInteger(a.suite) || a.suite < 0 || a.suite > 0xffff) throw new Error(E2EE_ERR.badRequest);
    await ownLiveDevice(ctx, userId, a.senderDeviceKeyId);

    if (roomId) {
      const room = await ctx.db.get(roomId);
      if (!room) throw new Error(E2EE_ERR.notFound);
      const existing = await ctx.db
        .query("mlsGroups")
        .withIndex("by_room_status", (q) => q.eq("roomId", roomId).eq("status", "active"))
        .first();
      if (existing) {
        if (a.replaces === undefined || existing._id !== a.replaces) throw new Error(E2EE_ERR.groupExists);
        // The roster check below rolls this back if the caller is not on the room's roster.
        if (!(await onRoster(ctx, existing, userId))) throw new Error(E2EE_ERR.forbidden);
        await ctx.db.patch(existing._id, { status: "retired" });
      } else if (a.replaces !== undefined) {
        throw new Error(E2EE_ERR.badRequest);
      }
    } else {
      const f = await ctx.db.get(requestId!);
      if (!f) throw new Error(E2EE_ERR.notFound);
      if (f.userId !== userId && f.friendId !== userId) throw new Error(E2EE_ERR.forbidden);
      const existing = await ctx.db
        .query("mlsGroups")
        .withIndex("by_request", (q) => q.eq("requestId", requestId!))
        .first();
      if (existing) throw new Error(E2EE_ERR.groupExists);
    }

    const now = Date.now();
    const groupId = await ctx.db.insert("mlsGroups", {
      ...(roomId ? { roomId } : { requestId }),
      status: "active",
      epoch: a.commit ? 1 : 0,
      groupInfo: a.groupInfo,
      suite: a.suite,
      pendingRemovals: 0,
      lastCommitAt: now,
    });
    const group = (await ctx.db.get(groupId))!;
    // The caller must be on the roster too (a room member, or a request party).
    if (!(await onRoster(ctx, group, userId))) throw new Error(E2EE_ERR.forbidden);
    const devices = await addLeaves(ctx, group, a.leaves, new Set());
    if (!devices.has(a.senderDeviceKeyId)) throw new Error(E2EE_ERR.badRequest);
    if (a.commit) {
      await ctx.db.insert("mlsCommits", {
        groupId,
        epoch: 1,
        commit: a.commit,
        senderDeviceKeyId: a.senderDeviceKeyId,
      });
    }
    await insertWelcomes(ctx, groupId, a.welcomes, devices, a.senderDeviceKeyId);
    return { groupId, epoch: group.epoch };
  },
});

const MAX_NEEDS_ADDS_ROSTER = 8;

/**
 * True when a live (keyed) device of someone on the roster holds no leaf in the group, so a
 * member should commit an add. Undefined when the roster is bigger than
 * MAX_NEEDS_ADDS_ROSTER. Cost: 1 roster range (<= 9 rows), then per person 1 device range
 * and 1 leaf range (each <= 40/80 rows, typically 1 to 5). No writes, no subscription:
 * callers must use it one-shot (design 8.9 cost table).
 */
async function groupNeedsAdds(ctx: QueryCtx, group: Doc<"mlsGroups">): Promise<boolean | undefined> {
  let people: Id<"users">[];
  if (group.roomId) {
    const roomId = group.roomId;
    const rows = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId))
      .take(MAX_NEEDS_ADDS_ROSTER + 1);
    if (rows.length > MAX_NEEDS_ADDS_ROSTER) return undefined;
    people = rows.map((r) => r.userId);
  } else if (group.requestId) {
    const f = await ctx.db.get(group.requestId);
    if (!f) return false;
    people = [f.userId, f.friendId];
  } else {
    return undefined;
  }
  for (const person of people) {
    const devices = await ctx.db
      .query("e2eeDevices")
      .withIndex("by_user_live", (q) => q.eq("userId", person).eq("revokedAt", undefined))
      .take(MAX_DEVICES_PER_USER);
    if (devices.length === 0) continue;
    const leaves = await ctx.db
      .query("mlsLeaves")
      .withIndex("by_user", (q) => q.eq("userId", person).eq("groupId", group._id))
      .take(MAX_DEVICES_PER_USER * 2);
    const held = new Set(leaves.map((l) => l.deviceKeyId));
    if (devices.some((d) => !held.has(d._id))) return true;
  }
  return false;
}

/** The active group of a room (or the group of a request), for a member of it. */
export const groupFor = query({
  args: { roomId: v.optional(v.id("rooms")), requestId: v.optional(v.id("friendships")) },
  handler: async (ctx, { userId, roomId, requestId }) => {
    if ((roomId === undefined) === (requestId === undefined)) throw new Error(E2EE_ERR.badRequest);
    const group = roomId
      ? await ctx.db
          .query("mlsGroups")
          .withIndex("by_room_status", (q) => q.eq("roomId", roomId).eq("status", "active"))
          .first()
      : await ctx.db
          .query("mlsGroups")
          .withIndex("by_request", (q) => q.eq("requestId", requestId!))
          .first();
    if (!group) return null;
    if (!(await onRoster(ctx, group, userId))) throw new Error(E2EE_ERR.forbidden);
    const needsAdds = await groupNeedsAdds(ctx, group);
    return {
      groupId: group._id,
      epoch: group.epoch,
      suite: group.suite,
      pendingRemovals: group.pendingRemovals,
      // Additive. Absent when the roster is too big to answer cheaply (clients fall back
      // to their own throttled check).
      ...(needsAdds === undefined ? {} : { needsAdds }),
    };
  },
});

/** The stored GroupInfo, for an external join. Roster-gated. */
export const getGroupInfo = query({
  args: { groupId: v.id("mlsGroups") },
  handler: async (ctx, { userId, groupId }) => {
    const group = await ctx.db.get(groupId);
    if (!group || group.status !== "active") return null;
    if (!(await onRoster(ctx, group, userId))) throw new Error(E2EE_ERR.forbidden);
    return { epoch: group.epoch, groupInfo: group.groupInfo, suite: group.suite };
  },
});

/** The leaves a member must remove next (bounded). Roster-gated like the commit. */
export const pendingLeaves = query({
  args: { groupId: v.id("mlsGroups") },
  handler: async (ctx, { userId, groupId }) => {
    const group = await ctx.db.get(groupId);
    if (!group) return null;
    await assertGroupAccess(ctx, group, userId);
    if (group.pendingRemovals <= 0) return { epoch: group.epoch, leafIndexes: [] as number[] };
    const rows = await ctx.db
      .query("mlsLeaves")
      .withIndex("by_group_pending", (q) => q.eq("groupId", groupId).eq("removalPending", true))
      .take(MAX_REMOVES);
    return { epoch: group.epoch, leafIndexes: rows.map((r) => r.leafIndex) };
  },
});

/**
 * Apply a member's commit. Accepted only when `epoch` is the group's current
 * epoch (otherwise E2EE_EPOCH_STALE: fetch commits, re-apply, retry) and the
 * sender is a live device of the caller holding a live leaf in the group.
 *
 * The server stays the roster authority: added leaves must belong to people on
 * the roster, and only leaves that are `removalPending` (flagged in the same
 * transaction as the roster change or device revoke) or belong to the caller
 * may be removed. A commit is NOT rejected for leaving other removals pending:
 * the next sender is gated on that instead (8.5).
 */
export const commit = mutation({
  args: {
    groupId: v.id("mlsGroups"),
    epoch: v.number(),
    senderDeviceKeyId: v.id("e2eeDevices"),
    commit: v.bytes(),
    groupInfo: v.bytes(),
    addLeaves: v.array(leafArg),
    removeLeafIndexes: v.array(v.number()),
    welcomes: v.array(welcomeArg),
  },
  handler: async (ctx, a) => {
    const { userId, groupId } = a;
    cap(a.commit, MAX_COMMIT);
    cap(a.groupInfo, MAX_GROUP_INFO);
    if (a.removeLeafIndexes.length > MAX_REMOVES) throw new Error(E2EE_ERR.tooBig);
    const group = await ctx.db.get(groupId);
    if (!group || group.status !== "active") throw new Error(E2EE_ERR.notFound);
    if (group.epoch !== a.epoch) throw new Error(E2EE_ERR.epochStale);
    await ownLiveDevice(ctx, userId, a.senderDeviceKeyId);
    const mine = await ctx.db
      .query("mlsLeaves")
      .withIndex("by_user", (q) => q.eq("userId", userId).eq("groupId", groupId))
      .take(MAX_DEVICES_PER_USER * 2);
    const senderLeaf = mine.find((l) => l.deviceKeyId === a.senderDeviceKeyId && !l.removalPending);
    if (!senderLeaf) throw new Error(E2EE_ERR.forbidden);

    const touched = new Set<number>([senderLeaf.leafIndex]);
    for (const idx of a.removeLeafIndexes) {
      checkLeafIndex(idx);
      if (touched.has(idx)) throw new Error(E2EE_ERR.badRequest);
      touched.add(idx);
      const leaf = await ctx.db
        .query("mlsLeaves")
        .withIndex("by_group", (q) => q.eq("groupId", groupId).eq("leafIndex", idx))
        .first();
      if (!leaf) throw new Error(E2EE_ERR.badRequest);
      if (!leaf.removalPending && leaf.userId !== userId) throw new Error(E2EE_ERR.forbidden);
      await ctx.db.delete(leaf._id);
    }
    // Removed indexes may be re-used by adds in the same commit.
    const adds = await addLeaves(ctx, group, a.addLeaves, new Set([senderLeaf.leafIndex]));
    await insertWelcomes(ctx, groupId, a.welcomes, adds, a.senderDeviceKeyId);
    const epoch = group.epoch + 1;
    await ctx.db.insert("mlsCommits", { groupId, epoch, commit: a.commit, senderDeviceKeyId: a.senderDeviceKeyId });
    await ctx.db.patch(groupId, { epoch, groupInfo: a.groupInfo, lastCommitAt: Date.now() });
    return { epoch };
  },
});

/**
 * Join by external commit (a new or recovering device of a roster member).
 * Roster-gated and epoch-serialized like [commit]. A device that already holds
 * a live leaf (resync) names it in `removeLeafIndex`, which is deleted in the
 * same step; any other duplicate is rejected.
 */
export const externalJoin = mutation({
  args: {
    groupId: v.id("mlsGroups"),
    epoch: v.number(),
    deviceKeyId: v.id("e2eeDevices"),
    commit: v.bytes(),
    groupInfo: v.bytes(),
    leafIndex: v.number(),
    removeLeafIndex: v.optional(v.number()),
    // Self-heal (design 8.9): the device lost its local group and cannot name its old leaf.
    // Replaces the device's single live leaf. Ignored when removeLeafIndex is given.
    resync: v.optional(v.boolean()),
  },
  handler: async (ctx, a) => {
    const { userId, groupId } = a;
    cap(a.commit, MAX_COMMIT);
    cap(a.groupInfo, MAX_GROUP_INFO);
    checkLeafIndex(a.leafIndex);
    const group = await ctx.db.get(groupId);
    if (!group || group.status !== "active") throw new Error(E2EE_ERR.notFound);
    if (group.epoch !== a.epoch) throw new Error(E2EE_ERR.epochStale);
    await ownLiveDevice(ctx, userId, a.deviceKeyId);
    if (!(await onRoster(ctx, group, userId))) throw new Error(E2EE_ERR.notOnRoster);

    const mine = await ctx.db
      .query("mlsLeaves")
      .withIndex("by_user", (q) => q.eq("userId", userId).eq("groupId", groupId))
      .take(MAX_DEVICES_PER_USER * 2);
    const own = mine.filter((l) => l.deviceKeyId === a.deviceKeyId);
    if (own.length > 0) {
      const old =
        a.removeLeafIndex === undefined && a.resync === true && own.length === 1
          ? own[0]
          : own.find((l) => l.leafIndex === a.removeLeafIndex);
      // Only a resync (the old leaf named) may replace it; one live leaf per device.
      if (!old || own.some((l) => l._id !== old._id && !l.removalPending)) throw new Error(E2EE_ERR.badRequest);
      await ctx.db.delete(old._id);
    } else if (a.removeLeafIndex !== undefined) {
      throw new Error(E2EE_ERR.badRequest);
    }
    const taken = await ctx.db
      .query("mlsLeaves")
      .withIndex("by_group", (q) => q.eq("groupId", groupId).eq("leafIndex", a.leafIndex))
      .first();
    if (taken) throw new Error(E2EE_ERR.badRequest);
    await ctx.db.insert("mlsLeaves", {
      groupId,
      deviceKeyId: a.deviceKeyId,
      userId,
      leafIndex: a.leafIndex,
      removalPending: false,
    });
    const epoch = group.epoch + 1;
    await ctx.db.insert("mlsCommits", { groupId, epoch, commit: a.commit, senderDeviceKeyId: a.deviceKeyId });
    await ctx.db.patch(groupId, { epoch, groupInfo: a.groupInfo, lastCommitAt: Date.now() });
    return { epoch };
  },
});

/** Commits after `fromEpoch`, oldest first, at most 100 (one ranged read). */
export const fetchCommits = query({
  args: { groupId: v.id("mlsGroups"), fromEpoch: v.number() },
  handler: async (ctx, { userId, groupId, fromEpoch }) => {
    const group = await ctx.db.get(groupId);
    if (!group) return null;
    await assertGroupAccess(ctx, group, userId);
    const rows = await ctx.db
      .query("mlsCommits")
      .withIndex("by_group_epoch", (q) => q.eq("groupId", groupId).gt("epoch", fromEpoch))
      .take(MAX_COMMITS_FETCHED);
    return {
      groupEpoch: group.epoch,
      more: rows.length === MAX_COMMITS_FETCHED,
      commits: rows.map((r) => ({
        epoch: r.epoch,
        commit: r.commit,
        senderDeviceKeyId: r.senderDeviceKeyId,
      })),
    };
  },
});

/**
 * Pick up this install's welcomes and delete them (consume). One bounded
 * `by_target` read; `more` says to call again.
 */
export const takeWelcomes = mutation({
  args: { deviceId: v.string() },
  handler: async (ctx, { userId, deviceId }) => {
    const rows = await ctx.db
      .query("e2eeDevices")
      .withIndex("by_user_device", (q) => q.eq("userId", userId).eq("deviceId", deviceId))
      .take(10);
    const d = rows.find((r) => r.revokedAt === undefined);
    if (!d) return { welcomes: [], more: false };
    const ws = await ctx.db
      .query("mlsWelcomes")
      .withIndex("by_target", (q) => q.eq("targetDeviceKeyId", d._id))
      .take(MAX_WELCOMES_TAKEN);
    for (const w of ws) await ctx.db.delete(w._id);
    return {
      welcomes: ws.map((w) => ({ groupId: w.groupId, welcome: w.welcome, createdAt: w.createdAt })),
      more: ws.length === MAX_WELCOMES_TAKEN,
    };
  },
});

// ── History keys ────────────────────────────────────────────────────────────

/** Store (or replace) this person's wrapped history key for one epoch of a group. */
export const putHistoryKey = mutation({
  args: { groupId: v.id("mlsGroups"), epoch: v.number(), wrapped: v.bytes() },
  handler: async (ctx, { userId, groupId, epoch, wrapped }) => {
    cap(wrapped, MAX_WRAPPED);
    if (!Number.isInteger(epoch) || epoch < 0) throw new Error(E2EE_ERR.badRequest);
    const group = await ctx.db.get(groupId);
    if (!group) throw new Error(E2EE_ERR.notFound);
    await assertGroupAccess(ctx, group, userId);
    if (epoch > group.epoch) throw new Error(E2EE_ERR.badRequest);
    const existing = await ctx.db
      .query("e2eeHistoryKeys")
      .withIndex("by_user_group_epoch", (q) => q.eq("userId", userId).eq("groupId", groupId).eq("epoch", epoch))
      .first();
    if (existing) await ctx.db.patch(existing._id, { wrapped });
    else await ctx.db.insert("e2eeHistoryKeys", { userId, groupId, epoch, wrapped });
    return null;
  },
});

/** This person's wrapped history keys for a group from an epoch on, at most 200. */
export const getHistoryKeys = query({
  args: { groupId: v.id("mlsGroups"), fromEpoch: v.optional(v.number()) },
  handler: async (ctx, { userId, groupId, fromEpoch }) => {
    const group = await ctx.db.get(groupId);
    if (!group) return null;
    await assertGroupAccess(ctx, group, userId);
    const rows = await ctx.db
      .query("e2eeHistoryKeys")
      .withIndex("by_user_group_epoch", (q) =>
        q.eq("userId", userId).eq("groupId", groupId).gte("epoch", fromEpoch ?? 0),
      )
      .take(MAX_HISTORY_KEYS);
    return {
      more: rows.length === MAX_HISTORY_KEYS,
      keys: rows.map((r) => ({ epoch: r.epoch, wrapped: r.wrapped })),
    };
  },
});
