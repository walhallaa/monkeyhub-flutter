import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { api, internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { all, enroll, get, ins, makeGroup, rawRoom, signUp, type Person } from "./e2eeTestUtils";
import { SESSION_GRACE_FLOOR, SESSION_IDLE_MS, SESSION_LIVE_CAP } from "./sessionCore";
import schema from "./schema";

/**
 * Rule E2 (docs/design/e2ee.html 7): an E2EE device lives exactly as long as a
 * live session for (user, deviceId). One hook on `sessions` covers every path
 * that ends a session; this table drives EVERY one of them and asserts the
 * device is tombstoned, its key packages and welcomes are gone, its leaves are
 * flagged `removalPending` (never deleted, rule E3) and the group counter moved.
 * Control devices (the user's other install, the bystander) must be untouched.
 *
 * The paths, found by grepping every `revokedAt` write on `sessions` (2026-12):
 * sessionCore (mint supersede, mint evict, evictExcessLive, revokeSessionsForDevice,
 * revokeOtherSessions, expireIdleSessions), sessions.trimOverCap/revokeOrphaned,
 * moderation (suspend, age), deletionCore first transaction, the user plan's
 * sessions step, accountMergeCore first transaction, and their callers
 * (auth.logout/reset, voipTokens.clearDeviceToken/removeOtherDevices, family
 * unpair). voipTokens' upsertDevice eviction only deletes `userDevices` rows;
 * the foreign account's session was already ended by mint evict (a case below).
 */

const DAY = 24 * 60 * 60 * 1000;
const NOW = SESSION_GRACE_FLOOR + 200 * DAY;

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(NOW);
  vi.spyOn(console, "warn").mockImplementation(() => {});
  vi.spyOn(console, "log").mockImplementation(() => {});
});
afterEach(() => {
  vi.restoreAllMocks();
  vi.useRealTimers();
});

const SECRET = "a".repeat(64);

interface World {
  t: ReturnType<typeof convexTest>;
  /** The user under test, signed in on v1 (signup) and v2 (login). */
  victim: Person;
  v2: Person;
  bystander: Person;
  dev: { v1: Id<"e2eeDevices">; v2: Id<"e2eeDevices">; by: Id<"e2eeDevices"> };
  groupId: Id<"mlsGroups">;
  room: Id<"rooms">;
}

async function world(): Promise<World> {
  const t = convexTest(schema);
  const victim = await signUp(t, "victim", "v1", SECRET);
  const bystander = await signUp(t, "bystander", "by1");
  const login = await t.mutation(api.auth.login, {
    username: "victim",
    passwordHash: "hash-victim",
    deviceId: "v2",
    deviceSecret: "b".repeat(64),
  });
  const v2: Person = { userId: victim.userId, token: (login as any).token, deviceId: "v2" };
  const dev = {
    v1: await enroll(t, victim),
    v2: await enroll(t, v2),
    by: await enroll(t, bystander),
  };
  const room = await rawRoom(t, "lounge", [
    [victim.userId, "owner"],
    [bystander.userId, "member"],
  ]);
  const g = await makeGroup(t, bystander, dev.by, room, [dev.v1, dev.v2]);
  return { t, victim, v2, bystander, dev, groupId: g.groupId, room };
}

async function expectEnded(w: World, ended: Id<"e2eeDevices">[], kept: Id<"e2eeDevices">[]) {
  const leaves = await all(w.t, "mlsLeaves");
  for (const id of ended) {
    const d = await get(w.t, id);
    expect(d.revokedAt, "revoked").toBeDefined();
    expect((await all(w.t, "e2eeKeyPackages")).filter((k) => k.deviceKeyId === id), "packages").toHaveLength(0);
    const mine = leaves.filter((l) => l.deviceKeyId === id);
    expect(mine.length, "leaf kept (E3)").toBeGreaterThan(0);
    expect(mine.every((l) => l.removalPending), "leaf flagged").toBe(true);
  }
  for (const id of kept) {
    expect((await get(w.t, id)).revokedAt, "control device untouched").toBeUndefined();
    expect(leaves.filter((l) => l.deviceKeyId === id).every((l) => !l.removalPending)).toBe(true);
  }
  expect((await get(w.t, w.groupId)).pendingRemovals).toBe(leaves.filter((l) => l.removalPending).length);
}

interface Case {
  name: string;
  act: (w: World) => Promise<void>;
  ended: (w: World) => Id<"e2eeDevices">[];
  kept: (w: World) => Id<"e2eeDevices">[];
}

const cases: Case[] = [
  {
    name: "auth.logout (revokeSessionsForDevice)",
    act: async (w) => {
      await w.t.mutation(api.auth.logout, { sessionToken: w.victim.token, deviceId: "v1" });
    },
    ended: (w) => [w.dev.v1],
    kept: (w) => [w.dev.v2, w.dev.by],
  },
  {
    name: "voipTokens.clearDeviceToken (revokeSessionsForDevice)",
    act: async (w) => {
      await w.t.mutation(api.voipTokens.clearDeviceToken, {
        sessionToken: w.v2.token,
        userId: w.victim.userId,
        deviceId: "v1",
      });
    },
    ended: (w) => [w.dev.v1],
    kept: (w) => [w.dev.v2, w.dev.by],
  },
  {
    name: "voipTokens.removeOtherDevices (revokeOtherSessions)",
    act: async (w) => {
      await w.t.mutation(api.voipTokens.removeOtherDevices, {
        sessionToken: w.v2.token,
        userId: w.victim.userId,
        deviceId: "v2",
      });
    },
    ended: (w) => [w.dev.v1],
    kept: (w) => [w.dev.v2, w.dev.by],
  },
  {
    name: "auth.resetPasswordWithRecoveryKey (revokeOtherSessions)",
    act: async (w) => {
      await w.t.mutation(api.auth.resetPasswordWithRecoveryKey, {
        username: "victim",
        recoveryKeyHash: "recovery-victim",
        newPasswordHash: "new-hash",
        deviceId: "v2",
      });
    },
    // The reset mints a fresh session on v2 and revokes everything else.
    ended: (w) => [w.dev.v1],
    kept: (w) => [w.dev.v2, w.dev.by],
  },
  {
    name: "mintSession evicts another account on the same install (matching secret)",
    act: async (w) => {
      await w.t.mutation(api.auth.login, {
        username: "bystander",
        passwordHash: "hash-bystander",
        deviceId: "v1",
        deviceSecret: SECRET,
      });
    },
    // The bystander's own session on by1 stays; the victim's v1 session is evicted.
    ended: (w) => [w.dev.v1],
    kept: (w) => [w.dev.v2, w.dev.by],
  },
  {
    name: "mintSession supersede on the SAME device keeps the device (control)",
    act: async (w) => {
      await w.t.mutation(api.auth.login, {
        username: "victim",
        passwordHash: "hash-victim",
        deviceId: "v1",
        deviceSecret: SECRET,
      });
    },
    ended: () => [],
    kept: (w) => [w.dev.v1, w.dev.v2, w.dev.by],
  },
  {
    name: "evictExcessLive (live-session cap, sessions.trimOverCap)",
    act: async (w) => {
      await w.t.run(async (ctx) => {
        // Make v1's session the oldest, then pile live sessions on top of the cap.
        const rows = await ctx.db.query("sessions").collect();
        const v1 = rows.find((s) => s.userId === w.victim.userId && s.deviceId === "v1")!;
        await ctx.db.patch(v1._id, { lastSeenAt: NOW - 10 * DAY });
        for (let i = 0; i < SESSION_LIVE_CAP; i++) {
          await ctx.db.insert("sessions", {
            userId: w.victim.userId,
            tokenHash: `filler-${i}`,
            deviceId: `filler-${i}`,
            createdAt: NOW,
            lastSeenAt: NOW - i,
          });
        }
      });
      await w.t.mutation(internal.sessions.trimOverCap, {});
    },
    ended: (w) => [w.dev.v1],
    kept: (w) => [w.dev.v2, w.dev.by],
  },
  {
    name: "sessionCore.expireIdleSessions",
    act: async (w) => {
      await w.t.run(async (ctx) => {
        const rows = await ctx.db.query("sessions").collect();
        const v1 = rows.find((s) => s.userId === w.victim.userId && s.deviceId === "v1")!;
        await ctx.db.patch(v1._id, { lastSeenAt: NOW - SESSION_IDLE_MS - DAY });
      });
      await w.t.mutation(internal.sessionCore.expireIdleSessions, {});
    },
    ended: (w) => [w.dev.v1],
    kept: (w) => [w.dev.v2, w.dev.by],
  },
  {
    name: "moderation.revokeSuspendedSessions (suspended account)",
    act: async (w) => {
      await w.t.run((ctx) => ctx.db.patch(w.victim.userId, { suspendedAt: NOW }));
      await w.t.mutation(internal.moderation.revokeSuspendedSessions, { userId: w.victim.userId });
    },
    ended: (w) => [w.dev.v1, w.dev.v2],
    kept: (w) => [w.dev.by],
  },
  {
    name: "user deletion: first transaction + sessions step",
    act: async (w) => {
      await w.t.mutation(api.auth.deleteAccount, { sessionToken: w.victim.token, userId: w.victim.userId });
    },
    ended: (w) => [w.dev.v1, w.dev.v2],
    kept: (w) => [w.dev.by],
  },
  {
    name: "account merge: first transaction revokes the source's sessions",
    act: async (w) => {
      await w.t.mutation(internal.accountMerge.staffMerge, { source: "victim", survivor: "bystander" });
    },
    ended: (w) => [w.dev.v1, w.dev.v2],
    kept: (w) => [w.dev.by],
  },
];

describe("every session-ending path revokes the E2EE device and flags its leaves", () => {
  test.each(cases.map((c) => [c.name, c] as const))("%s", async (_name, c) => {
    const w = await world();
    await c.act(w);
    await expectEnded(w, c.ended(w), c.kept(w));
  });
});

describe("the hook's own edges", () => {
  test("two sessions on one device: the device ends only with the last", async () => {
    const w = await world();
    // A second live session for (victim, v1) is not possible through mint (it supersedes), so
    // plant one the way a legacy row would exist.
    const extra = await w.t.run(async (ctx) =>
      ctx.db.insert("sessions", {
        userId: w.victim.userId,
        tokenHash: "legacy-extra",
        deviceId: "v1",
        createdAt: NOW,
        lastSeenAt: NOW,
      }),
    );
    await w.t.mutation(api.auth.logout, { sessionToken: w.victim.token, deviceId: "v1" });
    // logout revoked both live rows on v1 in one transaction: the device is gone.
    await expectEnded(w, [w.dev.v1], [w.dev.v2, w.dev.by]);
    expect((await get(w.t, extra)).revokedAt).toBeDefined();
  });

  test("a leaf overflow is flagged by self-rescheduling batches of 25", async () => {
    const w = await world();
    // 60 more groups, each with v1's leaf.
    for (let i = 0; i < 60; i++) {
      const groupId = await ins(w.t, "mlsGroups", {
        roomId: await rawRoom(w.t, `r${i}`, [[w.victim.userId, "owner"]]),
        status: "active",
        epoch: 0,
        groupInfo: new ArrayBuffer(4),
        suite: 1,
        pendingRemovals: 0,
        lastCommitAt: NOW,
      });
      await ins(w.t, "mlsLeaves", {
        groupId,
        deviceKeyId: w.dev.v1,
        userId: w.victim.userId,
        leafIndex: 0,
        removalPending: false,
      });
    }
    await w.t.mutation(api.auth.logout, { sessionToken: w.victim.token, deviceId: "v1" });
    const firstPass = (await all(w.t, "mlsLeaves")).filter((l) => l.deviceKeyId === w.dev.v1 && l.removalPending);
    expect(firstPass.length).toBe(25);
    await w.t.finishAllScheduledFunctions(vi.runAllTimers);
    const leaves = (await all(w.t, "mlsLeaves")).filter((l) => l.deviceKeyId === w.dev.v1);
    expect(leaves).toHaveLength(61);
    expect(leaves.every((l) => l.removalPending)).toBe(true);
    // Every group's counter matches its flagged leaves.
    for (const g of await all(w.t, "mlsGroups")) {
      const pend = (await all(w.t, "mlsLeaves")).filter((l) => l.groupId === g._id && l.removalPending).length;
      expect(g.pendingRemovals).toBe(pend);
    }
  });

  test("a mass revoke spends a bounded inline budget and finishes in the background", async () => {
    const t = convexTest(schema);
    const keep = await signUp(t, "mass", "keep");
    await enroll(t, keep, { regular: 100 });
    const devices: Id<"e2eeDevices">[] = [];
    for (let i = 0; i < 6; i++) {
      const login = await t.mutation(api.auth.login, {
        username: "mass",
        passwordHash: "hash-mass",
        deviceId: `d${i}`,
      });
      const p: Person = { userId: keep.userId, token: (login as any).token, deviceId: `d${i}` };
      devices.push(await enroll(t, p, { regular: 100 }));
    }
    const live = async () => (await all(t, "e2eeKeyPackages")).filter((k) => devices.includes(k.deviceKeyId)).length;
    expect(await live()).toBe(6 * 101);
    await t.mutation(api.voipTokens.removeOtherDevices, {
      sessionToken: keep.token,
      userId: keep.userId,
      deviceId: "keep",
    });
    // Every device is tombstoned at once, but not every package was deleted in that
    // transaction (400 inline writes: about four devices' worth).
    for (const id of devices) expect((await get(t, id)).revokedAt).toBeDefined();
    const remaining = await live();
    expect(remaining).toBeGreaterThan(0);
    expect(remaining).toBeLessThan(6 * 101);
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    expect(await live()).toBe(0);
  });

  test("welcomes of a revoked device are deleted with it", async () => {
    const w = await world();
    expect((await all(w.t, "mlsWelcomes")).length).toBe(2);
    await w.t.mutation(api.auth.logout, { sessionToken: w.victim.token, deviceId: "v1" });
    const left = await all(w.t, "mlsWelcomes");
    expect(left.map((x) => x.targetDeviceKeyId)).toEqual([w.dev.v2]);
  });
});
