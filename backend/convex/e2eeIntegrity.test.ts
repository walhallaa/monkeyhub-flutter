import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { api, internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { startRoomDeletion } from "./deletionCore";
import { drainDeletions, shrinkTuning } from "./deletionTestUtils";
import { all, bytes, enroll, get, ins, makeGroup, rawRoom, signUp, type Person } from "./e2eeTestUtils";
import { valuesAt } from "./integrity";
import schema from "./schema";
import { refKey, schemaRefs } from "./schemaRefs";

/**
 * Reference integrity of the E2EE tables (docs/design/e2ee.html section 7): a
 * deleted user or room leaves no E2EE row pointing at anything that is gone,
 * the membership writers flag leaves in the same transaction, and the three
 * string-aware integrity checks see what the generic scan cannot.
 */

type T = ReturnType<typeof convexTest>;

let restore: () => void;
beforeEach(() => {
  vi.useFakeTimers();
  vi.spyOn(console, "warn").mockImplementation(() => {});
  vi.spyOn(console, "log").mockImplementation(() => {});
  restore = shrinkTuning();
});
afterEach(() => {
  restore();
  vi.restoreAllMocks();
  vi.useRealTimers();
});

const E2EE_TABLES = new Set([
  "e2eeAccounts",
  "e2eeDevices",
  "e2eeKeyPackages",
  "mlsGroups",
  "mlsCommits",
  "mlsLeaves",
  "mlsWelcomes",
  "e2eeHistoryKeys",
]);
/** Pointers allowed to outlive their target, by their reference rule. */
const KEPT = new Set(["mlsCommits.senderDeviceKeyId"]);

/** Every v.id path of the E2EE tables, resolved: the dangling ones. */
async function dangling(t: T): Promise<string[]> {
  const refs = schemaRefs(schema as any).filter((r) => E2EE_TABLES.has(r.table));
  const out: string[] = [];
  for (const r of refs) {
    if (KEPT.has(refKey(r))) continue;
    const rows = await all(t, r.table);
    for (const row of rows) {
      for (const id of valuesAt(row, r.path)) {
        const hit = await t.run(async (ctx) => {
          try {
            return (await ctx.db.get(id as Id<any>)) !== null;
          } catch {
            return false;
          }
        });
        if (!hit) out.push(`${refKey(r)} ${row._id} -> ${id}`);
      }
    }
  }
  return out;
}

async function world() {
  const t = convexTest(schema);
  const alice = await signUp(t, "alice");
  const bob = await signUp(t, "bob");
  const aDev = await enroll(t, alice);
  const bDev = await enroll(t, bob);
  const r1 = await rawRoom(t, "one", [[alice.userId, "owner"], [bob.userId, "member"]]);
  const r2 = await rawRoom(t, "two", [[alice.userId, "owner"], [bob.userId, "member"]]);
  const g1 = (await makeGroup(t, alice, aDev, r1, [bDev])).groupId as Id<"mlsGroups">;
  const g2 = (await makeGroup(t, bob, bDev, r2, [aDev])).groupId as Id<"mlsGroups">;
  for (const g of [g1, g2]) {
    await t.mutation(api.e2ee.putHistoryKey, { sessionToken: bob.token, groupId: g, epoch: 1, wrapped: bytes(60, 2) });
    await t.mutation(api.e2ee.putHistoryKey, { sessionToken: alice.token, groupId: g, epoch: 1, wrapped: bytes(60, 3) });
  }
  return { t, alice, bob, aDev, bDev, r1, r2, g1, g2 };
}

describe("deletion leaves no dangling E2EE id", () => {
  test("a user: devices, packages, welcomes, history gone; leaves flagged and unlinked", async () => {
    const w = await world();
    expect(await dangling(w.t)).toEqual([]);
    await w.t.mutation(api.auth.deleteAccount, { sessionToken: w.alice.token, userId: w.alice.userId });
    await drainDeletions(w.t, vi.runAllTimers);

    expect(await get(w.t, w.alice.userId)).toBeNull();
    expect((await all(w.t, "e2eeAccounts")).map((a) => a.userId)).toEqual([w.bob.userId]);
    expect((await all(w.t, "e2eeDevices")).map((d) => d._id)).toEqual([w.bDev]);
    expect((await all(w.t, "e2eeKeyPackages")).every((k) => k.deviceKeyId === w.bDev)).toBe(true);
    expect((await all(w.t, "mlsWelcomes")).every((x) => x.targetDeviceKeyId === w.bDev)).toBe(true);
    expect((await all(w.t, "e2eeHistoryKeys")).every((h) => h.userId === w.bob.userId)).toBe(true);
    const leaves = await all(w.t, "mlsLeaves");
    const gone = leaves.filter((l) => l.deviceKeyId === undefined);
    expect(gone).toHaveLength(2);
    expect(gone.every((l) => l.removalPending && l.userId === undefined)).toBe(true);
    // Bob's leaves are live; each group counts exactly Alice's departed leaf.
    expect((await get(w.t, w.g1)).pendingRemovals).toBe(1);
    expect((await get(w.t, w.g2)).pendingRemovals).toBe(1);
    expect(await dangling(w.t)).toEqual([]);
  });

  test("a room: groups, commits, leaves, welcomes and history keys all go", async () => {
    const w = await world();
    await w.t.run((ctx) => startRoomDeletion(ctx, w.r1, { reason: "owner" }));
    await drainDeletions(w.t, vi.runAllTimers);
    expect(await get(w.t, w.r1)).toBeNull();
    expect(await get(w.t, w.g1)).toBeNull();
    for (const table of ["mlsCommits", "mlsLeaves", "mlsWelcomes", "e2eeHistoryKeys"]) {
      expect((await all(w.t, table)).every((r) => r.groupId === w.g2), table).toBe(true);
    }
    // The other room's group is intact.
    expect(await get(w.t, w.g2)).not.toBeNull();
    expect((await all(w.t, "mlsLeaves")).filter((l) => l.groupId === w.g2)).toHaveLength(2);
    expect(await dangling(w.t)).toEqual([]);
  });

  test("a friend request: declining deletes its group and everything under it", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const bob = await signUp(t, "bob");
    const aDev = await enroll(t, alice);
    const bDev = await enroll(t, bob);
    const reqId = await ins(t, "friendships", { userId: alice.userId, friendId: bob.userId, status: "pending", createdAt: 1 });
    await t.mutation(api.e2ee.createGroup, {
      sessionToken: alice.token,
      requestId: reqId,
      suite: 1,
      senderDeviceKeyId: aDev,
      groupInfo: bytes(20, 1),
      commit: bytes(20, 1),
      leaves: [aDev, bDev].map((deviceKeyId, i) => ({ deviceKeyId, leafIndex: i })),
      welcomes: [{ targetDeviceKeyId: bDev, welcome: bytes(10, 1) }],
    });
    const gid = (await all(t, "mlsGroups"))[0]._id;
    await t.mutation(api.e2ee.putHistoryKey, { sessionToken: alice.token, groupId: gid, epoch: 1, wrapped: bytes(60, 1) });
    // Account deletion's `social` step deletes the request through deleteFriendshipRow.
    await t.mutation(api.auth.deleteAccount, { sessionToken: bob.token, userId: bob.userId });
    await drainDeletions(t, vi.runAllTimers);
    for (const table of ["mlsGroups", "mlsLeaves", "mlsCommits", "mlsWelcomes", "e2eeHistoryKeys"]) {
      expect(await all(t, table), table).toEqual([]);
    }
    expect(await dangling(t)).toEqual([]);
  });
});

describe("membership writers flag the departing user's leaves", () => {
  async function pinned(act: (w: Awaited<ReturnType<typeof world>>) => Promise<void>) {
    const w = await world();
    await act(w);
    const leaves = (await all(w.t, "mlsLeaves")).filter((l) => l.groupId === w.g1);
    const bobs = leaves.filter((l) => l.userId === w.bob.userId);
    expect(bobs).toHaveLength(1);
    expect(bobs[0].removalPending).toBe(true);
    expect((await get(w.t, w.g1)).pendingRemovals).toBe(1);
    // The other room is untouched.
    expect((await get(w.t, w.g2)).pendingRemovals).toBe(0);
  }

  test("rooms.leave", () =>
    pinned(async (w) => {
      await w.t.mutation(api.rooms.leave, { sessionToken: w.bob.token, userId: w.bob.userId, roomId: w.r1 });
    }));

  test("roomAdmin.removeMember (kick, which also bans)", () =>
    pinned(async (w) => {
      await w.t.mutation(api.roomAdmin.removeMember, {
        sessionToken: w.alice.token,
        userId: w.alice.userId,
        roomId: w.r1,
        targetUserId: w.bob.userId,
      });
    }));
});

describe("the three string-aware integrity checks", () => {
  const drain = (t: T) => t.finishAllScheduledFunctions(vi.runAllTimers, 600);
  const key = (s: any, k: string) => s.violations.find((v: any) => v.key === k);

  test("a consistent world reports nothing", async () => {
    const w = await world();
    await w.t.mutation(internal.integrity.start, { pageSize: 5 });
    await drain(w.t);
    const s = (await w.t.query(internal.integrity.latest, {}))!;
    expect(s.status).toBe("done");
    expect(s.violations.filter((v: any) => v.key.startsWith("e2ee."))).toEqual([]);
    expect(s.cleanPaths).toBeGreaterThan(0);
  });

  test("a live device without a session, a leaf flag that disagrees, a member without a leaf", async () => {
    const w = await world();
    // (1) a live device whose session is gone (revoked without the hook: raw write).
    const ghost = await signUp(w.t, "ghost");
    await enroll(w.t, ghost);
    await w.t.run(async (ctx) => {
      const s = (await ctx.db.query("sessions").collect()).find((x) => x.userId === ghost.userId)!;
      await ctx.db.patch(s._id, { revokedAt: 5 });
    });
    // (2) a leaf of a revoked device that is not flagged (raw write, no hook).
    await w.t.run(async (ctx) => {
      await ctx.db.patch(w.bDev, { revokedAt: 5, revokedReason: "session_ended" });
    });
    // (3) a member with a live device and no live leaf: carol joins r1's roster only.
    const carol = await signUp(w.t, "carol");
    await enroll(w.t, carol);
    await ins(w.t, "roomMembers", { roomId: w.r1, userId: carol.userId, joinedAt: 1, role: "member" });

    await w.t.mutation(internal.integrity.start, { pageSize: 5 });
    await drain(w.t);
    const s = (await w.t.query(internal.integrity.latest, {}))!;
    expect(key(s, "e2ee.liveDeviceHasLiveSession")).toMatchObject({ dangling: 1, rule: "unruled" });
    expect(key(s, "e2ee.leafFlagMatchesDevice").dangling).toBe(2); // bob's leaf in each group
    const roster = key(s, "e2ee.rosterMatchesLeaves");
    expect(roster.dangling).toBeGreaterThanOrEqual(1);
    expect(roster.examples.join(" ")).toContain(`member ${carol.userId} has no live leaf`);
  });
});
