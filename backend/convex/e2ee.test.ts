import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { api } from "./_generated/api";
import { E2EE_ERR } from "./e2ee";
import { all, bytes, enroll, get, ins, makeGroup, rawRoom, signUp } from "./e2eeTestUtils";
import schema from "./schema";

/**
 * The E2EE API (e2ee.ts): device registration, key package claims, group
 * creation and commits with epoch serialization, roster gating, external
 * joins, welcomes and history keys. convex-test, no crypto: the server only
 * routes opaque bytes.
 */

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(Date.UTC(2026, 11, 5, 12, 0, 0));
});
afterEach(() => {
  vi.useRealTimers();
});

const fails = async (p: Promise<any>, code: string) => {
  await expect(p).rejects.toThrow(code);
};

async function world() {
  const t = convexTest(schema);
  const alice = await signUp(t, "alice");
  const bob = await signUp(t, "bob");
  const carol = await signUp(t, "carol");
  const aDev = await enroll(t, alice);
  const bDev = await enroll(t, bob);
  const room = await rawRoom(t, "lounge", [
    [alice.userId, "owner"],
    [bob.userId, "member"],
  ]);
  return { t, alice, bob, carol, aDev, bDev, room };
}

describe("registerDevice", () => {
  test("needs an account and a live session; creates 1 device and the packages", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const args = {
      sessionToken: alice.token,
      deviceId: alice.deviceId,
      sigPublic: bytes(32, 1),
      hpkePublic: bytes(32, 2),
      credential: bytes(64, 3),
      platform: "ios",
      keyPackages: [{ kp: bytes(300, 1) }],
    };
    await fails(t.mutation(api.e2ee.registerDevice, args), E2EE_ERR.noAccount);
    await t.mutation(api.e2ee.createAccount, { sessionToken: alice.token, askPublic: bytes(32, 9) });
    await fails(
      t.mutation(api.e2ee.createAccount, { sessionToken: alice.token, askPublic: bytes(32, 9) }),
      E2EE_ERR.accountExists,
    );
    // A device id with no live session of the caller's is refused.
    await fails(t.mutation(api.e2ee.registerDevice, { ...args, deviceId: "not-mine" }), E2EE_ERR.noSession);
    const r = await t.mutation(api.e2ee.registerDevice, args);
    expect(r).toMatchObject({ created: true, added: 1 });
    expect(await all(t, "e2eeDevices")).toHaveLength(1);
    expect(await all(t, "e2eeKeyPackages")).toHaveLength(1);
  });

  test("a second call refills up to the cap; one last resort only", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const dev = await enroll(t, alice, { regular: 98, lastResort: true });
    const again = await t.mutation(api.e2ee.registerDevice, {
      sessionToken: alice.token,
      deviceId: alice.deviceId,
      sigPublic: bytes(32, (await get(t, dev)).sigPublic.byteLength ? new Uint8Array((await get(t, dev)).sigPublic)[0] : 1),
      hpkePublic: bytes(32, 7),
      credential: bytes(64, 9),
      platform: "ios",
      keyPackages: [
        ...Array.from({ length: 10 }, () => ({ kp: bytes(300, 2) })),
        { kp: bytes(300, 3), lastResort: true },
      ],
    });
    expect(again).toMatchObject({ created: false, added: 2, remaining: 100 });
    const kps = await all(t, "e2eeKeyPackages");
    expect(kps.filter((k) => k.lastResort)).toHaveLength(1);
    expect(kps.filter((k) => !k.lastResort)).toHaveLength(100);
  });

  test("a changed signing key replaces the device: old one tombstoned, its packages gone", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const old = await enroll(t, alice);
    const fresh = await enroll(t, alice, { sigFill: 200 });
    expect(fresh).not.toBe(old);
    expect((await get(t, old)).revokedAt).toBeDefined();
    expect((await get(t, old)).revokedReason).toBe("replaced");
    const kps = await all(t, "e2eeKeyPackages");
    expect(kps.every((k) => k.deviceKeyId === fresh)).toBe(true);
  });

  test("oversized input is refused", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    await t.mutation(api.e2ee.createAccount, { sessionToken: alice.token, askPublic: bytes(32, 9) });
    await fails(
      t.mutation(api.e2ee.registerDevice, {
        sessionToken: alice.token,
        deviceId: alice.deviceId,
        sigPublic: bytes(32, 1),
        hpkePublic: bytes(32, 2),
        credential: bytes(100000, 3),
        platform: "ios",
        keyPackages: [],
      }),
      E2EE_ERR.tooBig,
    );
  });
});

describe("claimKeyPackages", () => {
  test("takes regular packages first and never deletes the last resort", async () => {
    const { t, alice, bDev, room } = await world();
    const claim = () =>
      t.mutation(api.e2ee.claimKeyPackages, { sessionToken: alice.token, deviceKeyIds: [bDev], roomId: room });
    for (let i = 0; i < 3; i++) {
      const [r] = await claim();
      expect(r.status).toBe("ok");
    }
    expect((await all(t, "e2eeKeyPackages")).filter((k) => k.deviceKeyId === bDev)).toHaveLength(1);
    for (let i = 0; i < 3; i++) {
      const [r] = await claim();
      expect(r.status).toBe("lastResort");
    }
    expect((await all(t, "e2eeKeyPackages")).filter((k) => k.deviceKeyId === bDev && k.lastResort)).toHaveLength(1);
  });

  test("the last resort stays even when refills sit behind it", async () => {
    const { t, alice, bob, bDev, room } = await world();
    // Refill after the last resort already exists: regular rows now come AFTER it.
    await t.mutation(api.e2ee.registerDevice, {
      sessionToken: bob.token,
      deviceId: bob.deviceId,
      sigPublic: bytes(32, new Uint8Array((await get(t, bDev)).sigPublic)[0]),
      hpkePublic: bytes(32, 7),
      credential: bytes(64, 9),
      platform: "ios",
      keyPackages: [{ kp: bytes(300, 77) }],
    });
    const out = [];
    for (let i = 0; i < 4; i++) {
      out.push(
        (await t.mutation(api.e2ee.claimKeyPackages, { sessionToken: alice.token, deviceKeyIds: [bDev], roomId: room }))[0].status,
      );
    }
    expect(out).toEqual(["ok", "ok", "ok", "ok"]);
    const [last] = await t.mutation(api.e2ee.claimKeyPackages, { sessionToken: alice.token, deviceKeyIds: [bDev], roomId: room });
    expect(last.status).toBe("lastResort");
  });

  test("strangers are refused; a revoked device reports revoked", async () => {
    const { t, alice, carol, bob, bDev, room } = await world();
    const [r] = await t.mutation(api.e2ee.claimKeyPackages, { sessionToken: carol.token, deviceKeyIds: [bDev] });
    expect(r.status).toBe("forbidden");
    expect((await all(t, "e2eeKeyPackages")).filter((k) => k.deviceKeyId === bDev)).toHaveLength(4);
    await t.mutation(api.auth.logout, { sessionToken: bob.token, deviceId: bob.deviceId });
    const [g] = await t.mutation(api.e2ee.claimKeyPackages, { sessionToken: alice.token, deviceKeyIds: [bDev], roomId: room });
    expect(g.status).toBe("revoked");
  });
});

describe("getAccountKeys", () => {
  test("room members see each other's live devices; strangers do not", async () => {
    const { t, alice, bob, carol, room, bDev } = await world();
    const ok = await t.query(api.e2ee.getAccountKeys, { sessionToken: alice.token, userIds: [bob.userId], roomId: room });
    expect(ok[0].devices.map((d: any) => d.deviceKeyId)).toEqual([bDev]);
    expect(ok[0].askPublic.byteLength).toBe(32);
    const no = await t.query(api.e2ee.getAccountKeys, { sessionToken: carol.token, userIds: [bob.userId] });
    expect(no[0]).toMatchObject({ forbidden: true });
    const noRoom = await t.query(api.e2ee.getAccountKeys, { sessionToken: carol.token, userIds: [bob.userId], roomId: room });
    expect(noRoom[0]).toMatchObject({ forbidden: true });
  });
});

describe("groups, commits and the roster", () => {
  test("createGroup writes group, commit, leaves, welcomes in one go; roster-gated", async () => {
    const { t, alice, bob, carol, aDev, bDev, room } = await world();
    const cDev = await enroll(t, carol);
    // Carol is not on the roster: her device cannot be a leaf.
    await fails(makeGroup(t, alice, aDev, room, [bDev, cDev]), E2EE_ERR.notOnRoster);
    expect(await all(t, "mlsGroups")).toHaveLength(0);
    expect(await all(t, "mlsLeaves")).toHaveLength(0);
    const g = await makeGroup(t, alice, aDev, room, [bDev]);
    expect(g.epoch).toBe(1);
    expect(await all(t, "mlsLeaves")).toHaveLength(2);
    expect(await all(t, "mlsWelcomes")).toHaveLength(1);
    expect(await all(t, "mlsCommits")).toHaveLength(1);
    await fails(makeGroup(t, alice, aDev, room, [bDev]), E2EE_ERR.groupExists);
    // A non-member cannot create a group in the room.
    const room2 = await rawRoom(t, "other", [[bob.userId, "owner"]]);
    await fails(makeGroup(t, alice, aDev, room2, []), E2EE_ERR.forbidden);
  });

  test("groupFor reports needsAdds when a keyed device holds no leaf", async () => {
    const { t, alice, bob, aDev, bDev, room } = await world();
    await makeGroup(t, alice, aDev, room, [bDev]);
    const q = () => t.query(api.e2ee.groupFor, { sessionToken: alice.token, roomId: room });
    expect((await q())?.needsAdds).toBe(false);
    // Bob links a second device: live, keyed, not in the group.
    await ins(t, "e2eeDevices", {
      userId: bob.userId,
      deviceId: "bob-second",
      sigPublic: bytes(32, 9),
      hpkePublic: bytes(32, 8),
      credential: bytes(64, 7),
      platform: "ios",
      createdAt: 1,
    });
    expect((await q())?.needsAdds).toBe(true);
  });

  test("createGroup replaces: retires exactly the active group, roster-gated", async () => {
    const { t, alice, bob, carol, aDev, bDev, room } = await world();
    const first = await makeGroup(t, alice, aDev, room, [bDev]);
    const reset = (p: any, dev: any, replaces: any) =>
      t.mutation(api.e2ee.createGroup, {
        sessionToken: p.token,
        roomId: room,
        suite: 1,
        senderDeviceKeyId: dev,
        groupInfo: bytes(100, 3),
        commit: bytes(50, 4),
        leaves: [aDev, bDev].map((deviceKeyId, i) => ({ deviceKeyId, leafIndex: i })),
        welcomes: [{ targetDeviceKeyId: bDev, welcome: bytes(40, 5) }],
        replaces,
      });
    const cDev = await enroll(t, carol);
    await fails(reset(carol, cDev, first.groupId), E2EE_ERR.forbidden);
    expect((await get(t, first.groupId)).status).toBe("active");
    await fails(reset(alice, aDev, undefined), E2EE_ERR.groupExists);
    const next = await reset(alice, aDev, first.groupId);
    expect((await get(t, first.groupId)).status).toBe("retired");
    expect((await get(t, next.groupId)).status).toBe("active");
    const ref = await t.query(api.e2ee.groupFor, { sessionToken: bob.token, roomId: room });
    expect(ref?.groupId).toBe(next.groupId);
  });

  test("takeWelcomes returns and deletes the device's welcomes", async () => {
    const { t, alice, bob, aDev, bDev, room } = await world();
    await makeGroup(t, alice, aDev, room, [bDev]);
    const out = await t.mutation(api.e2ee.takeWelcomes, { sessionToken: bob.token, deviceId: bob.deviceId });
    expect(out.welcomes).toHaveLength(1);
    expect(await all(t, "mlsWelcomes")).toHaveLength(0);
    expect((await t.mutation(api.e2ee.takeWelcomes, { sessionToken: bob.token, deviceId: bob.deviceId })).welcomes).toHaveLength(0);
  });

  test("two commits at the same epoch: exactly one wins, the other is stale", async () => {
    const { t, alice, bob, aDev, bDev, room } = await world();
    const { groupId } = await makeGroup(t, alice, aDev, room, [bDev]);
    const commitArgs = (p: any, dev: any) => ({
      sessionToken: p.token,
      groupId,
      epoch: 1,
      senderDeviceKeyId: dev,
      commit: bytes(30, 8),
      groupInfo: bytes(90, 6),
      addLeaves: [],
      removeLeafIndexes: [],
      welcomes: [],
    });
    const results = await Promise.allSettled([
      t.mutation(api.e2ee.commit, commitArgs(alice, aDev)),
      t.mutation(api.e2ee.commit, commitArgs(bob, bDev)),
    ]);
    expect(results.filter((r) => r.status === "fulfilled")).toHaveLength(1);
    const lost = results.find((r) => r.status === "rejected") as PromiseRejectedResult;
    expect(String(lost.reason)).toContain(E2EE_ERR.epochStale);
    expect((await get(t, groupId)).epoch).toBe(2);
    expect((await all(t, "mlsCommits")).map((c) => c.epoch).sort()).toEqual([1, 2]);
  });

  test("commit needs a live leaf; adds are roster-gated; welcomes only to added devices", async () => {
    const { t, alice, bob, carol, aDev, bDev, room } = await world();
    const cDev = await enroll(t, carol);
    const { groupId } = await makeGroup(t, alice, aDev, room, []);
    const base = {
      groupId,
      epoch: 1,
      commit: bytes(30, 8),
      groupInfo: bytes(90, 6),
      removeLeafIndexes: [],
    };
    // Bob has a device but no leaf yet: cannot commit.
    await fails(
      t.mutation(api.e2ee.commit, { ...base, sessionToken: bob.token, senderDeviceKeyId: bDev, addLeaves: [], welcomes: [] }),
      E2EE_ERR.forbidden,
    );
    // Carol is not on the roster.
    await fails(
      t.mutation(api.e2ee.commit, {
        ...base,
        sessionToken: alice.token,
        senderDeviceKeyId: aDev,
        addLeaves: [{ deviceKeyId: cDev, leafIndex: 1 }],
        welcomes: [],
      }),
      E2EE_ERR.notOnRoster,
    );
    // Welcome to a device the commit did not add.
    await fails(
      t.mutation(api.e2ee.commit, {
        ...base,
        sessionToken: alice.token,
        senderDeviceKeyId: aDev,
        addLeaves: [],
        welcomes: [{ targetDeviceKeyId: bDev, welcome: bytes(10, 1) }],
      }),
      E2EE_ERR.badRequest,
    );
    const ok = await t.mutation(api.e2ee.commit, {
      ...base,
      sessionToken: alice.token,
      senderDeviceKeyId: aDev,
      addLeaves: [{ deviceKeyId: bDev, leafIndex: 1 }],
      welcomes: [{ targetDeviceKeyId: bDev, welcome: bytes(10, 1) }],
    });
    expect(ok.epoch).toBe(2);
    // Same device again: duplicate.
    await fails(
      t.mutation(api.e2ee.commit, {
        ...base,
        epoch: 2,
        sessionToken: alice.token,
        senderDeviceKeyId: aDev,
        addLeaves: [{ deviceKeyId: bDev, leafIndex: 2 }],
        welcomes: [],
      }),
      E2EE_ERR.badRequest,
    );
  });

  test("a leave flags the leaf, counts it, gates removal to pending leaves, and the commit clears the counter", async () => {
    const { t, alice, bob, aDev, bDev, room } = await world();
    const { groupId } = await makeGroup(t, alice, aDev, room, [bDev]);
    const base = {
      sessionToken: alice.token,
      groupId,
      senderDeviceKeyId: aDev,
      commit: bytes(30, 8),
      groupInfo: bytes(90, 6),
      addLeaves: [],
      welcomes: [],
    };
    // Bob's leaf is live and not his to remove for Alice.
    await fails(t.mutation(api.e2ee.commit, { ...base, epoch: 1, removeLeafIndexes: [1] }), E2EE_ERR.forbidden);
    // Bob leaves the room through the real mutation: leaf flagged, counter 1.
    await t.mutation(api.rooms.leave, { sessionToken: bob.token, userId: bob.userId, roomId: room });
    expect((await get(t, groupId)).pendingRemovals).toBe(1);
    const pend = await t.query(api.e2ee.pendingLeaves, { sessionToken: alice.token, groupId });
    expect(pend).toMatchObject({ epoch: 1, leafIndexes: [1] });
    await t.mutation(api.e2ee.commit, { ...base, epoch: 1, removeLeafIndexes: [1] });
    const g = await get(t, groupId);
    expect(g.pendingRemovals).toBe(0);
    expect(g.epoch).toBe(2);
    expect(await all(t, "mlsLeaves")).toHaveLength(1);
  });

  test("externalJoin: roster-gated, epoch-serialized, one leaf per device, resync replaces", async () => {
    const { t, alice, bob, carol, aDev, room } = await world();
    const { groupId } = await makeGroup(t, alice, aDev, room, []);
    const bDev = (await all(t, "e2eeDevices")).find((d) => d.userId === bob.userId)._id;
    const join = (p: any, dev: any, o: any = {}) =>
      t.mutation(api.e2ee.externalJoin, {
        sessionToken: p.token,
        groupId,
        epoch: 1,
        deviceKeyId: dev,
        commit: bytes(20, 1),
        groupInfo: bytes(90, 2),
        leafIndex: 1,
        ...o,
      });
    const cDev = await enroll(t, carol);
    await fails(join(carol, cDev), E2EE_ERR.notOnRoster);
    await fails(join(bob, bDev, { epoch: 0 }), E2EE_ERR.epochStale);
    expect((await join(bob, bDev)).epoch).toBe(2);
    // A second join of the same device without naming its old leaf is a duplicate.
    await fails(join(bob, bDev, { epoch: 2, leafIndex: 2 }), E2EE_ERR.badRequest);
    // Resync: names the old leaf, which is replaced.
    expect((await join(bob, bDev, { epoch: 2, leafIndex: 2, removeLeafIndex: 1 })).epoch).toBe(3);
    const leaves = (await all(t, "mlsLeaves")).filter((l) => l.userId === bob.userId);
    expect(leaves.map((l) => l.leafIndex)).toEqual([2]);
    const info = await t.query(api.e2ee.getGroupInfo, { sessionToken: bob.token, groupId });
    expect(info?.epoch).toBe(3);
    // Self-heal without the old leaf index: resync replaces the device's single leaf.
    await fails(join(bob, bDev, { epoch: 3, leafIndex: 3 }), E2EE_ERR.badRequest);
    expect((await join(bob, bDev, { epoch: 3, leafIndex: 3, resync: true })).epoch).toBe(4);
    const after = (await all(t, "mlsLeaves")).filter((l) => l.userId === bob.userId);
    expect(after.map((l) => l.leafIndex)).toEqual([3]);
  });

  test("fetchCommits is bounded and access-gated; history keys round trip", async () => {
    const { t, alice, bob, carol, aDev, bDev, room } = await world();
    const { groupId } = await makeGroup(t, alice, aDev, room, [bDev]);
    const f = await t.query(api.e2ee.fetchCommits, { sessionToken: bob.token, groupId, fromEpoch: 0 });
    expect(f.commits.map((c: any) => c.epoch)).toEqual([1]);
    expect((await t.query(api.e2ee.fetchCommits, { sessionToken: bob.token, groupId, fromEpoch: 1 })).commits).toEqual([]);
    await expect(t.query(api.e2ee.fetchCommits, { sessionToken: carol.token, groupId, fromEpoch: 0 })).rejects.toThrow(E2EE_ERR.forbidden);

    await t.mutation(api.e2ee.putHistoryKey, { sessionToken: bob.token, groupId, epoch: 1, wrapped: bytes(80, 4) });
    await t.mutation(api.e2ee.putHistoryKey, { sessionToken: bob.token, groupId, epoch: 1, wrapped: bytes(80, 5) });
    const h = await t.query(api.e2ee.getHistoryKeys, { sessionToken: bob.token, groupId });
    expect(h.keys).toHaveLength(1);
    expect(new Uint8Array(h.keys[0].wrapped)[0]).toBe(5);
    await fails(t.mutation(api.e2ee.putHistoryKey, { sessionToken: bob.token, groupId, epoch: 9, wrapped: bytes(80, 4) }), E2EE_ERR.badRequest);
    // Alice sees none of Bob's keys.
    expect((await t.query(api.e2ee.getHistoryKeys, { sessionToken: alice.token, groupId })).keys).toHaveLength(0);
  });

  test("request groups: parties only; deleting the request deletes the group", async () => {
    const { t, alice, bob, carol, aDev } = await world();
    const reqId = await ins(t, "friendships", { userId: alice.userId, friendId: bob.userId, status: "pending", createdAt: 1 });
    const bDev = (await all(t, "e2eeDevices")).find((d) => d.userId === bob.userId)._id;
    const cDev = await enroll(t, carol);
    const mk = (p: any, dev: any, others: any[]) =>
      t.mutation(api.e2ee.createGroup, {
        sessionToken: p.token,
        requestId: reqId,
        suite: 1,
        senderDeviceKeyId: dev,
        groupInfo: bytes(50, 1),
        commit: bytes(20, 1),
        leaves: [dev, ...others].map((deviceKeyId, i) => ({ deviceKeyId, leafIndex: i })),
        welcomes: others.map((targetDeviceKeyId) => ({ targetDeviceKeyId, welcome: bytes(10, 1) })),
      });
    await fails(mk(carol, cDev, []), E2EE_ERR.forbidden);
    await fails(mk(alice, aDev, [cDev]), E2EE_ERR.notOnRoster);
    await mk(alice, aDev, [bDev]);
    expect(await all(t, "mlsGroups")).toHaveLength(1);
    // Declining/deleting the request goes through deleteFriendshipRow.
    await t.run(async (ctx) => {
      const { deleteFriendshipRow } = await import("./users");
      await deleteFriendshipRow(ctx, await ctx.db.get(reqId));
    });
    for (const table of ["mlsGroups", "mlsLeaves", "mlsCommits", "mlsWelcomes"]) {
      expect(await all(t, table), table).toHaveLength(0);
    }
  });
});
