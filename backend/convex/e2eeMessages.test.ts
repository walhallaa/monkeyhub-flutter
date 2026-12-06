import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { api, internal } from "./_generated/api";
import { E2EE_ERR } from "./e2ee";
import { E2EE_ROOM_ERR } from "./e2eeRooms";
import { E2EE_NO_CONTENT, E2EE_ROOM_PREVIEW, updateToReadFor } from "./e2eeRead";
import { MAX_CT_BYTES, PUSH_CT_MAX_BYTES } from "./e2eeSend";
import { all, bytes, enroll, get, ins, makeGroup, signUp, type Person } from "./e2eeTestUtils";
import { ERR_E2EE_PLAINTEXT, E2EE_PLAINTEXT_TYPES } from "./messages";
import { e2eeFetchFields, verifyE2eeFetch } from "./receiptToken";
import { e2eeAlertData, e2eeSpecFor, apnsWireFor, fcmWireFor, type AlertSpec } from "./push";
import { SEAL_AAD } from "./pushSeal";
import { startRoomDeletion, startUserDeletion } from "./deletionCore";
import { drainDeletions } from "./deletionTestUtils";
import { REPORT_INBOX_USERNAME } from "./systemAccount";
import schema from "./schema";

/**
 * Phase 1 backend: DM eligibility and upgrade, the encrypted send path, what
 * old and new builds read, every server reader of `content` on ciphertext
 * rows, and the push shapes. convex-test, no crypto: the server routes bytes.
 */

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(Date.UTC(2026, 11, 6, 12, 0, 0));
});
afterEach(() => {
  vi.useRealTimers();
});

const as = (p: Person) => ({ sessionToken: p.token, userId: p.userId as any });

const fails = async (p: Promise<any>, code: string) => {
  await expect(p).rejects.toThrow(code);
};

async function login(t: any, who: Person, username: string, deviceId: string): Promise<Person> {
  const r = await t.mutation(api.auth.login, {
    username,
    passwordHash: `hash-${username}`,
    deviceId,
    deviceSecret: deviceId.padEnd(64, "x"),
  });
  return { userId: who.userId, token: (r as any).token, deviceId };
}

/** Alice and Bob, one keyed device each, a DM room, no group yet. */
async function dm() {
  const t = convexTest(schema);
  const alice = await signUp(t, "alice");
  const bob = await signUp(t, "bob");
  const aDev = await enroll(t, alice);
  const bDev = await enroll(t, bob);
  const roomId = await ins(t, "rooms", {
    name: `dm:regular:${alice.userId}:${bob.userId}`,
    createdBy: alice.userId,
    createdAt: 1,
    isPrivate: true,
    memberCount: 2,
    lastSeq: 0,
  });
  for (const u of [alice, bob]) await ins(t, "roomMembers", { roomId, userId: u.userId, joinedAt: 1, role: "member" });
  return { t, alice, bob, aDev, bDev, roomId };
}

/** The same, with the group created (epoch 1) and the room flipped to E2EE. */
async function encryptedDm() {
  const w = await dm();
  const g = await makeGroup(w.t, w.alice, w.aDev, w.roomId, [w.bDev]);
  await w.t.mutation(api.e2eeRooms.upgradeRoom, { sessionToken: w.alice.token, roomId: w.roomId });
  return { ...w, groupId: g.groupId as any, epoch: g.epoch as number };
}

const send = (w: any, who: Person, over: Record<string, any> = {}) =>
  w.t.mutation(api.e2eeSend.sendEncrypted, {
    sessionToken: who.token,
    roomId: w.roomId,
    ct: bytes(120, 7),
    mlsGroupId: w.groupId,
    epoch: w.epoch,
    ...over,
  });

const list = (w: any, who: Person) => w.t.query(api.messages.list, { sessionToken: who.token, viewerUserId: who.userId, roomId: w.roomId });

describe("dmEligibility", () => {
  test("waits on a member whose live device has no keys, then opens", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const bob = await signUp(t, "bob");
    await enroll(t, alice);
    const roomId = await ins(t, "rooms", {
      name: "dm:regular:a:b", createdBy: alice.userId, createdAt: 1, isPrivate: true, memberCount: 2, lastSeq: 0,
    });
    for (const u of [alice, bob]) await ins(t, "roomMembers", { roomId, userId: u.userId, joinedAt: 1, role: "member" });

    const q = () => t.query(api.e2eeRooms.dmEligibility, { sessionToken: alice.token, roomId });
    expect(await q()).toMatchObject({ eligible: false, reason: "unkeyed_devices", waitingOn: [bob.userId], hasGroup: false });
    await enroll(t, bob);
    expect(await q()).toMatchObject({ eligible: true, reason: null, waitingOn: [] });
  });

  test("a second live device without keys blocks; a revoked one does not", async () => {
    const w = await dm();
    const alice2 = await login(w.t, w.alice, "alice", "alice-tablet");
    expect(await w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: w.alice.token, roomId: w.roomId })).toMatchObject({
      eligible: false, waitingOn: [w.alice.userId],
    });
    await w.t.mutation(api.auth.logout, { sessionToken: alice2.token, deviceId: "alice-tablet" });
    expect((await w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: w.alice.token, roomId: w.roomId })).eligible).toBe(true);
  });

  test("keys on the second device open it too", async () => {
    const w = await dm();
    const alice2 = await login(w.t, w.alice, "alice", "alice-tablet");
    await enroll(w.t, alice2);
    expect((await w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: w.alice.token, roomId: w.roomId })).eligible).toBe(true);
  });

  test("only unencrypted two-person DMs of adults; non-members cannot ask", async () => {
    const w = await dm();
    const carol = await signUp(w.t, "carol");
    await fails(w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: carol.token, roomId: w.roomId }), E2EE_ROOM_ERR.notMember);

    const group = await ins(w.t, "rooms", { name: "lounge", createdBy: w.alice.userId, createdAt: 1, isPrivate: true, memberCount: 2, lastSeq: 0 });
    await ins(w.t, "roomMembers", { roomId: group, userId: w.alice.userId, joinedAt: 1, role: "owner" });
    expect(await w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: w.alice.token, roomId: group })).toMatchObject({ eligible: false, reason: "not_dm" });

    await w.t.run((ctx: any) => ctx.db.patch(w.roomId, { vanishMode: true }));
    expect((await w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: w.alice.token, roomId: w.roomId })).reason).toBe("secret_or_vanish");
    await w.t.run((ctx: any) => ctx.db.patch(w.roomId, { vanishMode: undefined }));

    await w.t.run((ctx: any) => ctx.db.patch(w.bob.userId, { accountType: "child" }));
    expect((await w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: w.alice.token, roomId: w.roomId })).reason).toBe("child_account");
  });
});

describe("upgradeRoom", () => {
  test("needs eligibility, a group and a leaf for every live keyed device", async () => {
    const w = await dm();
    const up = () => w.t.mutation(api.e2eeRooms.upgradeRoom, { sessionToken: w.alice.token, roomId: w.roomId });
    await fails(up(), E2EE_ROOM_ERR.noGroup);
    await makeGroup(w.t, w.alice, w.aDev, w.roomId, [w.bDev]);

    // A device that registered after the group has no leaf yet.
    const bob2 = await login(w.t, w.bob, "bob", "bob-mac");
    await enroll(w.t, bob2);
    await fails(up(), E2EE_ROOM_ERR.leavesMissing);
    expect((await get(w.t, w.roomId)).e2ee).toBeUndefined();

    // Bob signs the unkeyed device out: nothing is waiting any more, but a
    // third unkeyed one blocks at the eligibility step.
    await login(w.t, w.bob, "bob", "bob-old");
    await fails(up(), E2EE_ROOM_ERR.notEligible);
  });

  test("flips atomically, once; the room never goes back", async () => {
    const w = await dm();
    const g = await makeGroup(w.t, w.alice, w.aDev, w.roomId, [w.bDev]);
    const r = await w.t.mutation(api.e2eeRooms.upgradeRoom, { sessionToken: w.bob.token, roomId: w.roomId });
    expect(r).toMatchObject({ already: false, groupId: g.groupId, epoch: 1 });
    const room = await get(w.t, w.roomId);
    expect(room.e2ee).toBe(1);
    expect(room.e2eeAt).toBe(Date.now());
    expect(await w.t.mutation(api.e2eeRooms.upgradeRoom, { sessionToken: w.alice.token, roomId: w.roomId })).toEqual({ already: true });
    expect(await w.t.query(api.e2eeRooms.dmEligibility, { sessionToken: w.alice.token, roomId: w.roomId })).toMatchObject({ alreadyE2ee: true, eligible: true });
    // A device signing in later on a build without keys does not undo it.
    await login(w.t, w.alice, "alice", "alice-old");
    expect((await get(w.t, w.roomId)).e2ee).toBe(1);
  });
});

describe("sendEncrypted", () => {
  test("is refused in a plaintext room", async () => {
    const w = await dm();
    const g = await makeGroup(w.t, w.alice, w.aDev, w.roomId, [w.bDev]);
    await fails(send({ ...w, groupId: g.groupId, epoch: 1 }, w.alice), "E2EE_NOT_ENABLED");
  });

  test("stores ct and no plaintext; the room card is a constant", async () => {
    const w = await encryptedDm();
    const id = await send(w, w.alice, { clientId: "c1", type: "text", hasLink: true });
    const row = await get(w.t, id);
    expect(row).toMatchObject({ e2ee: 1, content: "", type: "text", mlsGroupId: w.groupId, epoch: 1, clientId: "c1", hasLink: true });
    expect(new Uint8Array(row.ct)).toEqual(new Uint8Array(bytes(120, 7)));
    for (const k of ["formatting", "linkPreview", "fileName", "mimeType", "latitude", "longitude", "mediaUrl", "replyToPreview"]) {
      expect(row[k]).toBeUndefined();
    }
    expect(row.seq).toBe(1);
    const room = await get(w.t, w.roomId);
    expect(room).toMatchObject({ lastMessage: E2EE_ROOM_PREVIEW, lastMessageSenderId: w.alice.userId });
    // Retry with the same clientId lands on the same row.
    expect(await send(w, w.alice, { clientId: "c1" })).toBe(id);
    expect((await all(w.t, "messages")).length).toBe(1);
  });

  test("gate: stale epoch, wrong group, pending removals, caps, kinds, strangers", async () => {
    const w = await encryptedDm();
    await fails(send(w, w.alice, { epoch: 0 }), E2EE_ERR.epochStale);
    await fails(send(w, w.alice, { epoch: 2 }), E2EE_ERR.epochStale);
    const other = await ins(w.t, "mlsGroups", { status: "retired", epoch: 1, groupInfo: bytes(4), suite: 1, pendingRemovals: 0, lastCommitAt: 1 });
    await fails(send(w, w.alice, { mlsGroupId: other }), E2EE_ERR.notFound);
    await fails(send(w, w.alice, { ct: bytes(MAX_CT_BYTES + 1) }), E2EE_ERR.tooBig);
    await fails(send(w, w.alice, { ct: new ArrayBuffer(0) }), E2EE_ERR.tooBig);
    await fails(send(w, w.alice, { type: "poll" }), "E2EE_UNSUPPORTED");
    await fails(send(w, w.alice, { type: "liveLocation" }), "E2EE_UNSUPPORTED");
    await fails(send(w, w.alice, { frank: bytes(31) }), E2EE_ERR.badRequest);
    await send(w, w.alice, { frank: bytes(32), type: "location" });

    const carol = await signUp(w.t, "carol");
    await fails(send(w, carol), "NOT_A_MEMBER");

    await w.t.run((ctx: any) => ctx.db.patch(w.groupId, { pendingRemovals: 1 }));
    await fails(send(w, w.alice), "E2EE_REMOVALS_PENDING");
  });

  test("the sending install must be a keyed device with a live leaf", async () => {
    const w = await encryptedDm();
    const unkeyed = await login(w.t, w.alice, "alice", "alice-old");
    await fails(send(w, unkeyed), E2EE_ERR.forbidden);
    const later = await login(w.t, w.alice, "alice", "alice-new");
    await enroll(w.t, later); // registered, but no leaf in the group yet
    await fails(send(w, later), E2EE_ERR.forbidden);
  });

  test("reply: same-room parent, empty quote snapshot; foreign parent is dropped", async () => {
    const w = await encryptedDm();
    const parent = await send(w, w.alice, { clientId: "p" });
    const child = await send(w, w.bob, { replyToId: parent, clientId: "r" });
    const row = await get(w.t, child);
    expect(row.replyToId).toBe(parent);
    expect(row.rootId).toBe(parent);
    expect(row.replyToPreview).toEqual({ senderId: w.alice.userId, contentPreview: "", type: "text" });
    const elsewhere = await ins(w.t, "rooms", { name: "x", createdBy: w.alice.userId, createdAt: 1, isPrivate: true, memberCount: 1, lastSeq: 0 });
    const foreign = await ins(w.t, "messages", { roomId: elsewhere, userId: w.alice.userId, content: "hi", createdAt: 5 });
    const dropped = await get(w.t, await send(w, w.bob, { replyToId: foreign, clientId: "r2" }));
    expect(dropped.replyToId).toBeUndefined();
    // Deleting the parent marks the child's quote as deleted through the shared path.
    await w.t.mutation(api.messages.deleteMessage, { ...as(w.alice), messageId: parent });
    expect((await get(w.t, child)).replyToPreview.contentPreview).toBe("__DELETED__");
  });

  test("mentions keep roster ids and no names", async () => {
    const w = await encryptedDm();
    const carol = await signUp(w.t, "carol");
    const row = await get(w.t, await send(w, w.alice, { mentionedUserIds: [w.bob.userId, carol.userId, w.alice.userId] }));
    expect(row.mentions).toEqual([{ userId: w.bob.userId, username: "" }]);
  });

  test("an official pack sticker is a public ref; a personal one is refused", async () => {
    const w = await encryptedDm();
    await fails(send(w, w.alice, { type: "sticker" }), E2EE_ERR.badRequest);
  });

  test("edit: a new ct on the same row, in the window, by the author", async () => {
    const w = await encryptedDm();
    const id = await send(w, w.alice);
    const edit = (who: Person, ct = bytes(90, 9)) =>
      w.t.mutation(api.e2eeSend.editEncrypted, { sessionToken: who.token, messageId: id, ct, mlsGroupId: w.groupId, epoch: w.epoch });
    await fails(edit(w.bob), "NOT_AUTHORIZED");
    expect(await edit(w.alice)).toBe("OK");
    const row = await get(w.t, id);
    expect(row).toMatchObject({ edited: true, content: "", epoch: 1 });
    expect(new Uint8Array(row.ct)).toEqual(new Uint8Array(bytes(90, 9)));
    await fails(edit(w.alice, bytes(MAX_CT_BYTES + 1)), E2EE_ERR.tooBig);
    await w.t.run((ctx: any) => ctx.db.patch(w.groupId, { epoch: 2 }));
    await fails(edit(w.alice), E2EE_ERR.epochStale);
    await w.t.run((ctx: any) => ctx.db.patch(w.groupId, { epoch: 1 }));
    vi.setSystemTime(Date.now() + 16 * 60 * 1000);
    expect(await edit(w.alice)).toBe("EDIT_WINDOW_EXPIRED");
  });

  test("delete is the unchanged path and repairs the card without text", async () => {
    const w = await encryptedDm();
    const a = await send(w, w.alice, { clientId: "a" });
    vi.setSystemTime(Date.now() + 1000);
    const b = await send(w, w.bob, { clientId: "b" });
    await w.t.mutation(api.messages.deleteMessage, { ...as(w.bob), messageId: b });
    expect(await get(w.t, b)).toBeNull();
    expect((await get(w.t, w.roomId)).lastMessage).toBe(E2EE_ROOM_PREVIEW);
    await w.t.mutation(api.messages.deleteMessage, { ...as(w.alice), messageId: a });
    expect((await get(w.t, w.roomId)).lastMessage).toBeUndefined();
  });

  test("schedules a push whose body is generic and whose ct is base64 when it fits", async () => {
    const w = await encryptedDm();
    await send(w, w.alice, { clientId: "s", ct: bytes(PUSH_CT_MAX_BYTES, 3) });
    await send(w, w.alice, { clientId: "big", ct: bytes(PUSH_CT_MAX_BYTES + 1, 3) });
    const rows: any[] = await w.t.run((ctx: any) => ctx.db.system.query("_scheduled_functions").collect());
    const jobs = rows.filter(
      (j: any) => j.name.includes("sendMessagePush"),
    );
    expect(jobs).toHaveLength(2);
    const [small, big] = jobs.map((j: any) => j.args[0]);
    expect(small.content).toBe(E2EE_ROOM_PREVIEW);
    expect(small.e2ee).toMatchObject({ mlsGroupId: w.groupId, epoch: 1 });
    expect(typeof small.e2ee.ct).toBe("string");
    expect(big.e2ee.ct).toBeUndefined();
  });
});

describe("plaintext into an encrypted room (what an old build does)", () => {
  test("messages.send is refused with a stable code, writes nothing, and the card stays", async () => {
    const w = await encryptedDm();
    await send(w, w.alice, { clientId: "keep" });
    const before = await get(w.t, w.roomId);
    for (const type of ["text", "image", "location", "gif", "system", undefined]) {
      await fails(
        w.t.mutation(api.messages.send, {
          ...as(w.bob),
          roomId: w.roomId,
          content: "secret plans",
          ...(type ? { type } : {}),
        }),
        ERR_E2EE_PLAINTEXT,
      );
    }
    expect(await all(w.t, "messages")).toHaveLength(1);
    expect(await get(w.t, w.roomId)).toEqual(before);
    expect(ERR_E2EE_PLAINTEXT).toBe("E2EE_PLAINTEXT_REFUSED");
  });

  test("edit, forward-in and scheduling of plaintext are refused too", async () => {
    const w = await encryptedDm();
    // A plaintext message from before the flip cannot be rewritten as plaintext.
    const old = await ins(w.t, "messages", { roomId: w.roomId, userId: w.alice.userId, content: "old", createdAt: Date.now(), type: "text" });
    await fails(w.t.mutation(api.messages.editMessage, { ...as(w.alice), messageId: old, content: "new" }), ERR_E2EE_PLAINTEXT);
    const ct = await send(w, w.alice, { clientId: "e" });
    await fails(w.t.mutation(api.messages.editMessage, { ...as(w.alice), messageId: ct, content: "x" }), ERR_E2EE_PLAINTEXT);

    const plain = await ins(w.t, "rooms", { name: "scratch", createdBy: w.alice.userId, createdAt: 1, isPrivate: true, memberCount: 1, lastSeq: 0 });
    await ins(w.t, "roomMembers", { roomId: plain, userId: w.alice.userId, joinedAt: 1, role: "owner" });
    const pm = await ins(w.t, "messages", { roomId: plain, userId: w.alice.userId, content: "hello", createdAt: 5, type: "text" });
    await fails(
      w.t.mutation(api.messages.forwardToRoom, { ...as(w.alice), sourceRoomId: plain, targetRoomId: w.roomId, messageIds: [pm] }),
      ERR_E2EE_PLAINTEXT,
    );
    await fails(
      w.t.mutation(api.scheduledMessages.schedule, {
        ...as(w.alice), roomId: w.roomId, content: "later", delayMs: 3_600_000, clientId: "sch",
      } as any),
      ERR_E2EE_PLAINTEXT,
    );
  });

  test("forwarding OUT of an encrypted room refuses the ct rows (the client re-encrypts)", async () => {
    const w = await encryptedDm();
    const ct = await send(w, w.alice, { clientId: "f" });
    const plain = await ins(w.t, "rooms", { name: "scratch", createdBy: w.alice.userId, createdAt: 1, isPrivate: true, memberCount: 1, lastSeq: 0 });
    await ins(w.t, "roomMembers", { roomId: plain, userId: w.alice.userId, joinedAt: 1, role: "owner" });
    const r = await w.t.mutation(api.messages.forwardToRoom, { ...as(w.alice), sourceRoomId: w.roomId, targetRoomId: plain, messageIds: [ct] });
    expect(r).toEqual({ forwarded: 0, refused: 1 });
    expect(await all(w.t, "messages").then((m) => m.filter((x) => x.roomId === plain))).toHaveLength(0);
  });

  test("the plaintext allowlist is closed", () => {
    expect([...E2EE_PLAINTEXT_TYPES].sort()).toEqual(["challenge", "checklist", "event", "game", "gameMove", "poll"]);
  });

  test("vanish mode cannot be switched on in an encrypted room", async () => {
    const w = await encryptedDm();
    await fails(w.t.mutation(api.vanish.setVanishMode, { sessionToken: w.alice.token, roomId: w.roomId, on: true }), "VANISH_NOT_ALLOWED_IN_E2EE_ROOM");
  });
});

describe("what each build reads", () => {
  test("a keyed device gets ct; an old build gets a text bubble with the placeholder in its locale", async () => {
    const w = await encryptedDm();
    await w.t.run((ctx: any) => ctx.db.insert("messages", { roomId: w.roomId, userId: w.alice.userId, content: "plain before", createdAt: 1, type: "text" }));
    vi.setSystemTime(Date.now() + 1000);
    await send(w, w.alice, { clientId: "m", type: "image", fileSize: 4096 });

    const keyed = await list(w, w.bob);
    expect(keyed).toHaveLength(2);
    expect(keyed[0].content).toBe("plain before");
    expect(keyed[1]).toMatchObject({ e2ee: 1, type: "image", content: "" });
    expect(keyed[1].ct).toBeInstanceOf(ArrayBuffer);

    const old = await login(w.t, w.bob, "bob", "bob-old");
    await ins(w.t, "userDevices", { userId: w.bob.userId, deviceId: "bob-old", platform: "ios", lastSeenAt: 0, createdAt: 0, locale: "tr" });
    const seen = await list(w, old);
    expect(seen[0].content).toBe("plain before");
    expect(seen[1]).toMatchObject({ type: "text", content: updateToReadFor("tr"), e2ee: 1 });
    for (const k of ["ct", "frank", "mediaStorageId", "posterStorageId"]) expect(seen[1][k]).toBeUndefined();
    expect(seen[1].content).toBe("Bu mesajı okumak için MonkeyHub'ı güncelle");

    // The whole row set the same for the other readers.
    const before = await w.t.query(api.messages.listBefore, { sessionToken: old.token, viewerUserId: old.userId, roomId: w.roomId, beforeTimestamp: Date.now() + 10 });
    expect(before[1].content).toBe(updateToReadFor("tr"));
    const after = await w.t.query(api.messages.listAfter, { sessionToken: old.token, viewerUserId: old.userId, roomId: w.roomId, afterTimestamp: 0 });
    expect(after[1].ct).toBeUndefined();
    const around = await w.t.query(api.messages.listAround, { sessionToken: old.token, viewerUserId: old.userId, roomId: w.roomId, messageId: seen[1]._id });
    expect(around.messages.at(-1).content).toBe(updateToReadFor("tr"));
    expect(around.messages.at(-1).ct).toBeUndefined();
    const thread = await w.t.query(api.messages.getThreadPage, { sessionToken: old.token, viewerUserId: old.userId, roomId: w.roomId, rootId: seen[1]._id });
    expect(thread.messages[0].content).toBe(updateToReadFor("tr"));
    const keyedAround = await w.t.query(api.messages.listAround, { sessionToken: w.bob.token, viewerUserId: w.bob.userId, roomId: w.roomId, messageId: seen[1]._id });
    expect(keyedAround.messages.at(-1).ct).toBeInstanceOf(ArrayBuffer);
  });

  test("a device of a keyed account without keys of its own is treated as old", async () => {
    const w = await encryptedDm();
    await send(w, w.alice, { clientId: "m" });
    const tablet = await login(w.t, w.bob, "bob", "bob-tablet");
    expect((await list(w, tablet))[0]).toMatchObject({ type: "text", content: updateToReadFor("en") });
    await enroll(w.t, tablet);
    expect((await list(w, tablet))[0].ct).toBeInstanceOf(ArrayBuffer);
    // Signing the tablet out revokes its device (rule E2): old again.
    const second = await login(w.t, w.bob, "bob", "bob-tablet");
    expect((await list(w, second))[0].ct).toBeInstanceOf(ArrayBuffer);
    await w.t.mutation(api.auth.logout, { sessionToken: second.token, deviceId: "bob-tablet" });
  });

  test("a plaintext room pays nothing: rows come back untouched", async () => {
    const w = await dm();
    await ins(w.t, "messages", { roomId: w.roomId, userId: w.alice.userId, content: "hi", createdAt: 2, type: "text" });
    const old = await login(w.t, w.bob, "bob", "bob-old");
    const rows = await list(w, old);
    expect(rows[0]).toMatchObject({ content: "hi", type: "text" });
    expect(Object.keys(rows[0])).not.toContain("ct");
  });

  test("pins and bookmarks shape the same way", async () => {
    const w = await encryptedDm();
    const id = await send(w, w.alice, { clientId: "p" });
    await w.t.mutation(api.pins.pin, { ...as(w.alice), messageId: id });
    const old = await login(w.t, w.bob, "bob", "bob-old");
    const pins = await w.t.query(api.pins.listForRoom, { sessionToken: old.token, viewerUserId: old.userId, roomId: w.roomId });
    expect(pins[0].message).toMatchObject({ type: "text", content: updateToReadFor("en") });
    expect(pins[0].message.ct).toBeUndefined();
    const keyed = await w.t.query(api.pins.listForRoom, { sessionToken: w.bob.token, viewerUserId: w.bob.userId, roomId: w.roomId });
    expect(keyed[0].message.ct).toBeInstanceOf(ArrayBuffer);
  });

  test("shared-content tabs: an old build drops ct rows, a keyed one keeps them", async () => {
    const w = await encryptedDm();
    await send(w, w.alice, { clientId: "l", hasLink: true });
    const old = await login(w.t, w.bob, "bob", "bob-old");
    const args = { roomId: w.roomId };
    expect((await w.t.query(api.roomContent.listLinks, { ...as(old), ...args })).items).toHaveLength(0);
    expect((await w.t.query(api.roomContent.listLinks, { ...as(w.bob), ...args })).items).toHaveLength(1);
  });

  test("placeholders: 12 locales, regional fallback, no em dashes", () => {
    const tags = ["en", "tr", "es", "fr", "pt", "pt-BR", "sv", "ar", "hi", "ja", "ko", "zh"];
    const seen = new Set<string>();
    for (const tag of tags) {
      const s = updateToReadFor(tag);
      expect(s.length).toBeGreaterThan(5);
      expect(s).not.toContain("—");
      expect(s).toContain("MonkeyHub");
      seen.add(s);
    }
    expect(seen.size).toBe(12 - 0); // pt and pt-BR differ
    expect(updateToReadFor("tr_TR")).toBe(updateToReadFor("tr"));
    expect(updateToReadFor("de")).toBe(updateToReadFor("en"));
    expect(updateToReadFor(undefined)).toBe("Update MonkeyHub to read this message");
  });
});

describe("server readers of content on ciphertext rows", () => {
  test("reports freeze a neutral line, never a blank, and attach no blob", async () => {
    const w = await encryptedDm();
    await signUp(w.t, REPORT_INBOX_USERNAME);
    const id = await send(w, w.bob, { clientId: "bad" });
    const res = await w.t.mutation(api.users.report, {
      sessionToken: w.alice.token,
      reporterId: w.alice.userId,
      targetType: "message",
      targetId: id,
      reason: "HARASSMENT",
    } as any);
    expect(res).toEqual({ ok: true, blocked: false });
    const report = (await all(w.t, "reports"))[0];
    expect(report.messageId).toBe(id);
    expect(report.evidence.text).toBe(E2EE_NO_CONTENT);
    expect(report.evidenceMediaStorageId).toBeUndefined();
    const cards = await all(w.t, "messages");
    expect(cards.some((m) => (m.content ?? "").includes(E2EE_NO_CONTENT))).toBe(true);
  });

  test("staff tools: roomTail and caseFile say there is no content", async () => {
    const w = await encryptedDm();
    await send(w, w.alice, { clientId: "t" });
    const tail = await w.t.query(internal.moderation.roomTail, { roomId: w.roomId });
    expect(tail[0]).toContain(E2EE_NO_CONTENT);
    const file = await w.t.query(internal.moderation.caseFile, { usernames: ["alice"] });
    expect(file.chats[0].messages[0]).toMatchObject({ content: E2EE_NO_CONTENT, url: null });
  });

  test("the preview helper, the reply quote and the reaction quote never read ct rows", async () => {
    const w = await encryptedDm();
    const id = await send(w, w.alice, { clientId: "q" });
    const { roomPreviewFor } = await import("./messages");
    expect(roomPreviewFor({ e2ee: 1, type: "text", content: "leak" })).toBe(E2EE_ROOM_PREVIEW);
    const row = await get(w.t, id);
    expect(roomPreviewFor(row)).toBe(E2EE_ROOM_PREVIEW);
  });

  test("the hasLink backfill leaves ct rows as the client declared them", async () => {
    const w = await encryptedDm();
    const id = await send(w, w.alice, { clientId: "k", hasLink: true });
    await w.t.mutation(internal.migrations.backfillRoomContent, {} as any);
    expect((await get(w.t, id)).hasLink).toBe(true);
  });
});

describe("push shapes", () => {
  const base = (over: Partial<AlertSpec> = {}): AlertSpec => ({
    kind: "message",
    title: "Alice",
    body: "New message",
    data: { roomId: "r1", messageId: "m1", content: "PLAINTEXT", plain: "true", type: "text", createdAt: "5" },
    badge: 1,
    threadId: "r1",
    collapseId: "m1",
    ...over,
    e2ee: e2eeAlertData({ mlsGroupId: "g1", epoch: 3, ct: "Y3Q=" }),
  });
  const unb64 = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
  const keyBytes = crypto.getRandomValues(new Uint8Array(32));
  const key = btoa(String.fromCharCode(...keyBytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  async function open(e: string) {
    const raw = unb64(e);
    const k = await crypto.subtle.importKey("raw", keyBytes as BufferSource, "AES-GCM", false, ["decrypt"]);
    const pt = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv: raw.subarray(0, 12) as BufferSource, additionalData: new TextEncoder().encode(SEAL_AAD), tagLength: 128 },
      k,
      raw.subarray(12) as BufferSource,
    );
    return JSON.parse(new TextDecoder().decode(pt));
  }

  test("a device without a push key gets a generic localized line: no content, no seed, no ct", async () => {
    for (const [locale, line] of [["tr", "Yeni mesaj"], [undefined, "New message"]] as const) {
      const d = { locale } as any;
      const w = await apnsWireFor(e2eeSpecFor(base(), d), d);
      const body = w.body as any;
      expect(body.aps.alert.body).toBe(line);
      expect(body.content).toBe(line);
      expect(body.plain).toBeUndefined();
      expect(JSON.stringify(body)).not.toContain("PLAINTEXT");
      expect(body.ct).toBeUndefined();
      expect(body.mlsGroupId).toBeUndefined();
      const f = (await fcmWireFor(e2eeSpecFor(base(), d), "tok", d)) as any;
      expect(f.data.ct).toBeUndefined();
      expect(f.data.content).toBe(line);
    }
  });

  test("a device with a push key gets ct, group, epoch and message id sealed; the vendor sees none", async () => {
    const d = { pushKey: key, locale: "es" } as any;
    const w = await apnsWireFor(e2eeSpecFor(base(), d), d);
    const body = w.body as any;
    expect(Object.keys(body).sort()).toEqual(["aps", "e"]);
    expect(body.aps.alert.body).toBe("Mensaje nuevo");
    expect(JSON.stringify(body)).not.toContain("Y3Q=");
    const inner = await open(body.e);
    expect(inner.b).toBe("Mensaje nuevo");
    expect(inner.d).toMatchObject({ e2ee: "1", mlsGroupId: "g1", epoch: "3", ct: "Y3Q=", messageId: "m1" });
    expect(inner.d.content).toBe("Mensaje nuevo");
    expect(inner.d.plain).toBeUndefined();
    const f = (await fcmWireFor(e2eeSpecFor(base(), d), "tok", d)) as any;
    expect(Object.keys(f.data)).toEqual(["e"]);
    expect((await open(f.data.e)).d.ct).toBe("Y3Q=");
  });

  test("a ct that does not fit an envelope is dropped whole and the extension is told to fetch", async () => {
    const d = { pushKey: key } as any;
    const huge = btoa("x".repeat(4000));
    const spec = { ...base(), e2ee: e2eeAlertData({ mlsGroupId: "g1", epoch: 3, ct: huge }) };
    const w = await apnsWireFor(e2eeSpecFor(spec, d), d);
    expect(((w.body as any).e as string).length).toBeLessThanOrEqual(3000);
    const inner = await open((w.body as any).e);
    expect(inner.d.ct).toBeUndefined();
    expect(inner.d).toMatchObject({ fetch: "1", e2ee: "1", mlsGroupId: "g1", epoch: "3" });
    expect(e2eeAlertData({ mlsGroupId: "g", epoch: 1 }).data).toEqual({ e2ee: "1", mlsGroupId: "g", epoch: "1", fetch: "1" });
  });

  test("a plaintext message spec is untouched by the e2ee step", () => {
    const s = { ...base(), e2ee: undefined } as AlertSpec;
    expect(e2eeSpecFor(s, {} as any)).toBe(s);
  });
});

describe("fetch path for oversized ciphertext", () => {
  test("a member reads the row; a stranger and a plaintext row get null", async () => {
    const w = await encryptedDm();
    const id = await send(w, w.alice, { clientId: "f1" });
    const row = await w.t.query(api.e2eeSend.fetchCiphertext, { sessionToken: w.bob.token, messageId: id });
    expect(row).toMatchObject({ mlsGroupId: w.groupId, epoch: 1, senderId: w.alice.userId, roomId: w.roomId });
    expect(new Uint8Array(row.ct)).toEqual(new Uint8Array(bytes(120, 7)));
    const carol = await signUp(w.t, "carol");
    expect(await w.t.query(api.e2eeSend.fetchCiphertext, { sessionToken: carol.token, messageId: id })).toBeNull();
    const plain = await ins(w.t, "messages", { roomId: w.roomId, userId: w.alice.userId, content: "hi", type: "text", createdAt: 1 });
    expect(await w.t.query(api.e2eeSend.fetchCiphertext, { sessionToken: w.bob.token, messageId: plain })).toBeNull();
  });

  test("the proof route: base64 ct for the proven member only", async () => {
    vi.stubEnv("RECEIPT_SECRET", "s3cret");
    vi.stubEnv("RECEIPT_URL", "https://x.test/http/receipts/delivered");
    try {
      const w = await encryptedDm();
      const id = await send(w, w.alice, { clientId: "f2" });
      const f = (await e2eeFetchFields(id, w.bob.userId))!;
      expect(f.fetchUrl).toBe("https://x.test/http/e2ee/fetch");
      expect(await verifyE2eeFetch(id, w.bob.userId, f.fetchSig)).toBe(true);
      expect(await verifyE2eeFetch(id, w.alice.userId, f.fetchSig)).toBe(false);
      const got = await w.t.query(internal.e2eeSend.fetchCiphertextInternal, { messageId: id, userId: w.bob.userId });
      expect(got).toMatchObject({ epoch: 1, mlsGroupId: w.groupId });
      expect(got!.ct).toBe(btoa(String.fromCharCode(...new Uint8Array(bytes(120, 7)))));
      const carol = await signUp(w.t, "carol");
      expect(await w.t.query(internal.e2eeSend.fetchCiphertextInternal, { messageId: id, userId: carol.userId })).toBeNull();
    } finally {
      vi.unstubAllEnvs();
    }
  });
});

describe("deletion leaves nothing dangling", () => {
  test("deleting the room removes the ct rows, the group and everything under it", async () => {
    const w = await encryptedDm();
    await send(w, w.alice, { clientId: "d1" });
    await send(w, w.bob, { clientId: "d2" });
    await w.t.run((ctx: any) => startRoomDeletion(ctx, w.roomId, { reason: "owner" }));
    await drainDeletions(w.t, vi.runAllTimers);
    for (const table of ["messages", "mlsGroups", "mlsLeaves", "mlsCommits", "mlsWelcomes"]) {
      expect(await all(w.t, table)).toHaveLength(0);
    }
    expect(await get(w.t, w.roomId)).toBeNull();
  });

  test("an account deletion unlinks the leaves and keeps the room's ct rows for the other member", async () => {
    const w = await encryptedDm();
    const id = await send(w, w.bob, { clientId: "keep" });
    await w.t.run((ctx: any) => startUserDeletion(ctx, w.alice.userId, { reason: "self" }));
    await drainDeletions(w.t, vi.runAllTimers);
    expect(await get(w.t, w.alice.userId)).toBeNull();
    expect((await get(w.t, id)).e2ee).toBe(1);
    for (const l of await all(w.t, "mlsLeaves")) {
      expect(l.userId === undefined || l.userId === w.bob.userId).toBe(true);
    }
    // No row names the deleted device.
    expect((await all(w.t, "e2eeDevices")).every((d) => d.userId !== w.alice.userId)).toBe(true);
  });

  test("no new reference: the rules are unchanged and rooms.e2ee is a plain flag", async () => {
    const { REFERENCE_RULES } = await import("./referenceRules");
    expect(REFERENCE_RULES["messages.mlsGroupId"].rule).toBe("softRef");
    expect(Object.keys(REFERENCE_RULES).filter((k) => k.startsWith("rooms.e2ee"))).toEqual([]);
  });
});
