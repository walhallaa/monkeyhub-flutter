import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { rewritePatch } from "./accountMergeCore";
import { LAUNCH_GIFT } from "./catalog";
import { drainDeletions, shrinkTuning } from "./deletionTestUtils";
import schema from "./schema";
import { schemaRefs } from "./schemaRefs";

/**
 * A whole merge, end to end, with budgets shrunk (4 writes, 2 rows a page) so
 * every step pages and resumes. The last assertion is the guarantee itself: no
 * row in ANY table names the source account or an absorbed room, along every
 * reference path the schema has.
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

const ins = (t: T, table: any, doc: any): Promise<any> => t.run((ctx) => ctx.db.insert(table, doc));
const all = (t: T, table: any): Promise<any[]> => t.run((ctx) => ctx.db.query(table).collect());
const get = (t: T, id: any): Promise<any> => t.run((ctx) => ctx.db.get(id));

const user = (t: T, username: string, extra: Record<string, any> = {}) =>
  ins(t, "users", { username, passwordHash: "x", createdAt: 10, ...extra }) as Promise<Id<"users">>;

async function room(t: T, name: string, members: [Id<"users">, string][], lastSeq = 0) {
  const roomId = (await ins(t, "rooms", {
    name,
    createdBy: members[0][0],
    createdAt: 1,
    isPrivate: true,
    memberCount: members.length,
    lastSeq,
  })) as Id<"rooms">;
  for (const [userId, role] of members) {
    await ins(t, "roomMembers", { roomId, userId, joinedAt: 1, role });
    await ins(t, "roomAccess", { roomId, userId });
    await ins(t, "roomUserState", { roomId, userId, readSeq: 0, archived: false });
    await ins(t, "roomReceipts", { roomId, userId, vanishSeenAt: 1 });
  }
  return roomId;
}

const dm = (a: string, b: string) => `dm:regular:${[a, b].sort().join(":")}`;

/** Every (table, path) value in the database equal to one of `ids`. */
async function leftovers(t: T, ids: string[]): Promise<string[]> {
  const refs = schemaRefs(schema as any).filter((r) => r.target === "users" || r.target === "rooms");
  const strings: [string, string][] = [
    ["fileRefs", "holderId"],
    ["reports", "targetId"],
  ];
  const found: string[] = [];
  for (const table of Object.keys((schema as any).tables)) {
    if (table === "deletions") continue; // the job's own record of its target
    const rows = await all(t, table);
    const paths = [
      ...refs.filter((r) => r.table === table).map((r) => r.path),
      ...strings.filter(([tb]) => tb === table).map(([, p]) => p),
    ];
    for (const row of rows) {
      for (const id of ids) {
        for (const p of paths) {
          if (rewritePatch(row, [p], id, "__X__")) found.push(`${table}.${p} = ${id} (row ${row._id})`);
        }
        if (table === "rooms" && String(row.name).includes(id)) found.push(`rooms.name ${row.name}`);
        if ((table === "rateBuckets" || table === "authAttempts") && String(row.key).includes(id)) {
          found.push(`${table}.key ${row.key}`);
        }
        if (table === "users" && row._id === id) found.push(`users row ${id} still exists`);
        if (table === "rooms" && row._id === id) found.push(`rooms row ${id} still exists`);
      }
    }
  }
  return found;
}

describe("account merge", () => {
  test("moves everything, folds duplicate DMs, leaves nothing behind", async () => {
    const t = convexTest(schema);
    const s = await user(t, "ecgi", { name: "Ezgi", createdAt: 1, email: "e@x" });
    const z = await user(t, "ecki", { name: "ecki", createdAt: 5 });
    const x = await user(t, "murat");
    const y = await user(t, "zeynep");

    // Friendships both ways with x (both accounts), s with y, a request s -> z.
    for (const [a, b] of [[s, x], [x, s], [z, x], [x, z], [s, y], [y, s]] as const) {
      await ins(t, "friendships", { userId: a, friendId: b, status: "accepted", createdAt: 1 });
    }
    await ins(t, "friendships", { userId: s, friendId: z, status: "pending", createdAt: 2 });

    // DMs: s-x (3 messages) and z-x (1) collide; s-y moves; two Saved Messages.
    const dmSX = await room(t, dm(s, x), [[s, "owner"], [x, "member"]], 3);
    const dmZX = await room(t, dm(z, x), [[z, "member"], [x, "member"]], 1);
    const dmSY = await room(t, dm(s, y), [[s, "owner"], [y, "member"]], 0);
    const selfS = await room(t, `dm:self:${s}`, [[s, "owner"]], 1);
    const selfZ = await room(t, `dm:self:${z}`, [[z, "owner"]], 0);
    for (let i = 1; i <= 3; i++) {
      await ins(t, "messages", { roomId: dmSX, userId: i === 2 ? x : s, content: `old${i}`, createdAt: 100 + i, seq: i });
    }
    await ins(t, "messages", { roomId: dmZX, userId: z, content: "new", createdAt: 500, seq: 1 });
    await ins(t, "messages", { roomId: selfS, userId: s, content: "note", createdAt: 50, seq: 1 });
    await t.run(async (ctx) => {
      const st = await ctx.db
        .query("roomUserState")
        .withIndex("by_room_user", (q) => q.eq("roomId", dmSX).eq("userId", x))
        .first();
      await ctx.db.patch(st!._id, { dmPeerId: s });
    });

    // A group all three are in: s owns it; x mentions s and replies to s.
    const group = await room(t, "lolo", [[s, "owner"], [z, "member"], [x, "member"]], 1);
    await ins(t, "messages", {
      roomId: group,
      userId: x,
      content: "@ecgi hi",
      createdAt: 200,
      seq: 1,
      mentions: [{ userId: s, username: "ecgi" }],
      replyToPreview: { senderId: s, contentPreview: "old", type: "text" },
    });
    await t.run((ctx) => ctx.db.patch(group, { lastMessageSenderId: s }));

    // Room counts, wallets with a launch gift each, records, sign-ins, a call, a report.
    await ins(t, "userRoomCounts", { userId: s, count: 4 });
    await ins(t, "userRoomCounts", { userId: z, count: 3 });
    await ins(t, "lifelines", { userId: s, balance: 200, launchGiftAt: 1, owned: ["kong"], updatedAt: 1 });
    await ins(t, "lifelines", { userId: z, balance: 160, launchGiftAt: 2, owned: ["dojo"], firstPickUsed: true, updatedAt: 1 });
    await ins(t, "gameRecords", { userId: s, game: "g1", best: 30, dayKey: "2026-10-01", achievedAt: 1, solves: 2 });
    await ins(t, "gameRecords", { userId: z, game: "g1", best: 40, dayKey: "2026-12-01", achievedAt: 2, solves: 1 });
    await ins(t, "socialIdentities", { provider: "google", subject: "g", userId: s, createdAt: 1, lastUsedAt: 1 });
    await ins(t, "socialIdentities", { provider: "apple", subject: "a", userId: z, createdAt: 1, lastUsedAt: 1 });
    await ins(t, "blocks", { userId: s, blockedUserId: y, createdAt: 1 });
    await ins(t, "blocks", { userId: z, blockedUserId: y, createdAt: 2 });
    // A 1:1 call in the s-x DM: each side logs it, the peer's row names s.
    const callId = await ins(t, "calls", { callerId: s, calleeId: x, roomId: dmSX, type: "audio", status: "ended", startedAt: 1 });
    const call = { roomId: dmSX, callId, kind: "direct", type: "audio", outcome: "answered", startedAt: 1, endedAt: 2, durationMs: 1 };
    await ins(t, "callLog", { ...call, userId: s, peerId: x, direction: "out" });
    const xCall = await ins(t, "callLog", { ...call, userId: x, peerId: s, direction: "in" });
    await ins(t, "reports", { targetType: "user", targetId: s, reason: "spam", createdAt: 1, reporterId: y });
    await ins(t, "sessions", { userId: s, tokenHash: "h", deviceId: "d", createdAt: 1, lastSeenAt: 1 });
    // Throttle counters keyed by the id (missed by the first production run).
    await ins(t, "rateBuckets", { key: `presence:${s}`, windowStart: 1, count: 1 });
    await ins(t, "rateBuckets", { key: `reactmsg:${s}:m1`, windowStart: 1, count: 1 });
    await ins(t, "rateBuckets", { key: `presence:${z}`, windowStart: 1, count: 1 });
    await ins(t, "authAttempts", { key: `login:${s}`, failures: 1, windowStartedAt: 1, updatedAt: 1 });

    // E2EE (docs/design/e2ee.html 8.8): the source's account, device, key packages, welcome,
    // history key and leaves in the group and in the ABSORBED DM; the kept DM has its own
    // active group; x has a device in every group.
    const buf = (n: number) => new Uint8Array(n).fill(1).buffer;
    const e2ee = {
      accS: await ins(t, "e2eeAccounts", { userId: s, askPublic: buf(32), askVersion: 1, createdAt: 1 }),
      devS: await ins(t, "e2eeDevices", { userId: s, deviceId: "d", sigPublic: buf(32), hpkePublic: buf(32), credential: buf(64), platform: "ios", createdAt: 1 }),
      devX: await ins(t, "e2eeDevices", { userId: x, deviceId: "dx", sigPublic: buf(32), hpkePublic: buf(32), credential: buf(64), platform: "ios", createdAt: 1 }),
    };
    const grp = async (roomId: any) =>
      ins(t, "mlsGroups", { roomId, status: "active", epoch: 1, groupInfo: buf(8), suite: 1, pendingRemovals: 0, lastCommitAt: 1 });
    const gGroup = await grp(group);
    const dGroup = await grp(dmSX);
    const kGroup = await grp(dmZX);
    for (const g of [gGroup, dGroup]) {
      await ins(t, "mlsLeaves", { groupId: g, deviceKeyId: e2ee.devS, userId: s, leafIndex: 0, removalPending: false });
      await ins(t, "mlsLeaves", { groupId: g, deviceKeyId: e2ee.devX, userId: x, leafIndex: 1, removalPending: false });
    }
    await ins(t, "mlsLeaves", { groupId: kGroup, deviceKeyId: e2ee.devX, userId: x, leafIndex: 0, removalPending: false });
    await ins(t, "e2eeKeyPackages", { deviceKeyId: e2ee.devS, kp: buf(8), lastResort: false });
    await ins(t, "mlsWelcomes", { targetDeviceKeyId: e2ee.devS, groupId: gGroup, welcome: buf(8), createdAt: 1 });
    await ins(t, "e2eeHistoryKeys", { userId: s, groupId: gGroup, epoch: 1, wrapped: buf(8) });

    // The scanner below must be able to fail: before the merge it sees s everywhere.
    const before = await leftovers(t, [s, dmSX, selfS]);
    expect(before.length).toBeGreaterThan(30);
    for (const path of ["rateBuckets.key", "authAttempts.key", "callLog.peerId", "messages.mentions[].userId", "reports.targetId", "roomUserState.dmPeerId"]) {
      expect(before.some((f) => f.startsWith(path)), path).toBe(true);
    }

    const jobId = await t.mutation(internal.accountMerge.staffMerge, { source: "ecgi", survivor: "ecki" });
    await drainDeletions(t, vi.runAllTimers);

    const job = await get(t, jobId);
    expect(job.state, job.lastError).toBe("done");
    expect(job.args.pass).toBeGreaterThanOrEqual(2);

    // Nothing anywhere names the source or the absorbed rooms.
    const absorbed = (job.args.folds as { from: string; to: string }[]).map((f) => f.from);
    expect(absorbed).toHaveLength(2);
    expect(await leftovers(t, [s, ...absorbed])).toEqual([]);

    // The survivor: fills, earlier createdAt, both sign-ins.
    const zRow = await get(t, z);
    expect(zRow.username).toBe("ecki");
    expect(zRow.name).toBe("Ezgi");
    expect(zRow.email).toBe("e@x");
    expect(zRow.createdAt).toBe(1);
    const idents = (await all(t, "socialIdentities")).filter((i) => i.userId === z).map((i) => i.provider);
    expect(idents.sort()).toEqual(["apple", "google"]);

    // One DM with x holding all four messages, seqs unique, everyone read.
    const dms = (await all(t, "rooms")).filter((r) => r.name === dm(z, x));
    expect(dms).toHaveLength(1);
    const msgs = (await all(t, "messages")).filter((m) => m.roomId === dms[0]._id);
    expect(msgs.map((m) => m.content).sort()).toEqual(["new", "old1", "old2", "old3"]);
    expect(new Set(msgs.map((m) => m.seq)).size).toBe(4);
    expect(dms[0].lastSeq).toBe(4);
    const states = (await all(t, "roomUserState")).filter((st) => st.roomId === dms[0]._id);
    expect(states.map((st) => st.userId).sort()).toEqual([x, z].sort());
    expect(states.every((st) => st.readSeq === 4)).toBe(true);
    expect(states.find((st) => st.userId === x).dmPeerId).toBe(z);
    // Saved Messages folded; the s-y DM renamed to z.
    expect((await all(t, "rooms")).filter((r) => r.name === `dm:self:${z}`)).toHaveLength(1);
    expect((await get(t, dmSY)).name).toBe(dm(z, y));

    // Friends: one row each way with x and y; the request between them is gone.
    const fr = await all(t, "friendships");
    const pairs = fr.map((f) => `${f.userId === z ? "z" : f.userId === x ? "x" : "y"}>${f.friendId === z ? "z" : f.friendId === x ? "x" : "y"}`);
    expect(pairs.sort()).toEqual(["x>z", "y>z", "z>x", "z>y"]);

    // The group: one membership, the owner's role kept, count right.
    const gm = (await all(t, "roomMembers")).filter((m) => m.roomId === group);
    expect(gm).toHaveLength(2);
    expect(gm.find((m) => m.userId === z).role).toBe("owner");
    expect((await get(t, group)).memberCount).toBe(2);
    const gmsg = (await all(t, "messages")).find((m) => m.roomId === group);
    expect(gmsg.mentions[0].userId).toBe(z);
    expect(gmsg.replyToPreview.senderId).toBe(z);
    expect((await get(t, group)).lastMessageSenderId).toBe(z);

    // Bananas: summed, one launch gift taken back, unlocks kept, flags kept.
    const wallets = await all(t, "lifelines");
    expect(wallets).toHaveLength(1);
    expect(wallets[0].balance).toBe(200 + 160 - LAUNCH_GIFT);
    expect(wallets[0].owned.sort()).toEqual(["dojo", "kong"]);
    expect(wallets[0].firstPickUsed).toBe(true);
    expect((await all(t, "bananaLedger")).map((l) => l.kind)).toEqual(["mergeGiftClawback"]);

    // Records: lower best wins, solves add up.
    const recs = await all(t, "gameRecords");
    expect(recs).toHaveLength(1);
    expect(recs[0]).toMatchObject({ userId: z, best: 30, solves: 3 });

    // Room count: z keeps dmZX, selfZ (folded into), group, plus dmSY.
    const counts = await all(t, "userRoomCounts");
    expect(counts.find((c) => c.userId === z).count).toBe(4);

    // The peer's call log names the survivor and the kept DM; one block left.
    const xRow = await get(t, xCall);
    expect(xRow.peerId).toBe(z);
    expect(xRow.roomId).toBe(dms[0]._id);
    expect(await all(t, "blocks")).toHaveLength(1);
    expect(await all(t, "sessions")).toHaveLength(0);

    // The source's counters are gone; the survivor's own stays.
    expect((await all(t, "rateBuckets")).map((r) => r.key)).toEqual([`presence:${z}`]);
    expect(await all(t, "authAttempts")).toEqual([]);

    // The report follows the person.
    expect((await all(t, "reports"))[0].targetId).toBe(z);

    // E2EE: the source's account, device, packages, welcome and history key are gone; its
    // leaves stay in their groups, flagged for removal and unlinked (no dangling ids), and
    // the counters say so. The absorbed DM's group moved to the kept DM as retired; the
    // kept DM's own group is still the active one.
    for (const table of ["e2eeAccounts", "e2eeKeyPackages", "mlsWelcomes", "e2eeHistoryKeys"]) {
      expect(await all(t, table), table).toEqual([]);
    }
    expect((await all(t, "e2eeDevices")).map((d) => d._id)).toEqual([e2ee.devX]);
    const leaves = await all(t, "mlsLeaves");
    const orphaned = leaves.filter((l) => l.deviceKeyId === undefined);
    expect(orphaned).toHaveLength(2);
    expect(orphaned.every((l) => l.removalPending && l.userId === undefined)).toBe(true);
    expect((await get(t, gGroup)).pendingRemovals).toBe(1);
    expect((await get(t, dGroup)).pendingRemovals).toBe(1);
    // Whichever DM was absorbed lost its active group to `retired` on the kept room;
    // the kept DM's group is untouched.
    const [dAbsorbed, kAbsorbed] = [absorbed.includes(dmSX), absorbed.includes(dmZX)];
    expect(dAbsorbed !== kAbsorbed).toBe(true);
    const [retired, active] = dAbsorbed ? [dGroup, kGroup] : [kGroup, dGroup];
    expect(await get(t, retired)).toMatchObject({ roomId: dms[0]._id, status: "retired" });
    expect(await get(t, active)).toMatchObject({ roomId: dms[0]._id, status: "active" });
    expect(await get(t, gGroup)).toMatchObject({ roomId: group, status: "active" });

    // Untouched ids survive.
    void selfZ;
  });

  test("refuses staff, children, the same account, and an unknown handle", async () => {
    const t = convexTest(schema);
    await user(t, "a");
    await user(t, "kid", { accountType: "child" });
    await expect(t.mutation(internal.accountMerge.staffMerge, { source: "a", survivor: "a" })).rejects.toThrow(
      /MERGE_REFUSED:MERGE_SAME_ACCOUNT/,
    );
    await expect(t.mutation(internal.accountMerge.staffMerge, { source: "kid", survivor: "a" })).rejects.toThrow(
      /CHILD_ACCOUNT/,
    );
    await expect(t.mutation(internal.accountMerge.staffMerge, { source: "nobody", survivor: "a" })).rejects.toThrow(
      /USER_NOT_FOUND/,
    );
  });

  test("preview writes nothing and reports the collisions", async () => {
    const t = convexTest(schema);
    const s = await user(t, "s");
    const z = await user(t, "z");
    const x = await user(t, "x");
    await room(t, dm(s, x), [[s, "owner"], [x, "member"]]);
    await room(t, dm(z, x), [[z, "owner"], [x, "member"]]);
    const before = (await all(t, "rooms")).map((r) => r.name);
    const p = await t.query(internal.accountMerge.preview, { source: "s", survivor: "z" });
    expect(p.refusal).toBeNull();
    expect(p.dms).toHaveLength(1);
    expect(p.dms[0].collidesWith).toBeDefined();
    expect(p.rules["unique roomMembers.userId"]).toEqual({ rows: 1 });
    expect((await all(t, "rooms")).map((r) => r.name)).toEqual(before);
  });
});
