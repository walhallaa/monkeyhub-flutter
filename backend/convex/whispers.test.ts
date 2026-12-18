import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { badgeTotalFor } from "./badges";
import { canSeeMessage, guardWhisper, whispersAllowedFor } from "./whisperCore";
import { whisperLine } from "./whisperCopy";

/**
 * Whispers (docs/design/whispers.html): the leak matrix, the guard's refusals,
 * the per-viewer counters and the readiness rule. A 6-person room, `a` the
 * sender, `b` and `c` the people whispered to, `d` `e` `f` the outsiders.
 */

type T = ReturnType<typeof convexTest>;
type U = { token: string; userId: any };

async function signUp(t: T, username: string): Promise<U> {
  return (await t.mutation(api.auth.signup, {
    username,
    name: username,
    passwordHash: `hash-${username}`,
    recoveryKeyHash: `recovery-${username}`,
    deviceId: `device-${username}`,
  })) as any;
}

const as = (u: U) => ({ sessionToken: u.token, userId: u.userId });
const tok = (u: U) => ({ sessionToken: u.token });
const view = (u: U) => ({ sessionToken: u.token, viewerUserId: u.userId });

async function setup(opts: { notReady?: string[]; names?: string[] } = {}) {
  const t = convexTest(schema);
  const names = opts.names ?? ["a", "b", "c", "d", "e", "f"];
  const users: Record<string, U> = {};
  for (const n of names) users[n] = await signUp(t, n);
  const roomId = await t.run(async (ctx) => {
    const now = Date.now();
    const roomId = await ctx.db.insert("rooms", {
      name: "gossip",
      createdBy: users[names[0]].userId,
      createdAt: now - 10_000,
      isPrivate: true,
      memberCount: names.length,
      lastSeq: 0,
    } as any);
    for (const [i, n] of names.entries()) {
      const userId = users[n].userId;
      await ctx.db.insert("roomMembers", {
        roomId, userId, joinedAt: now - 10_000, role: i === 0 ? "owner" : "member",
      } as any);
      await ctx.db.insert("roomAccess", { roomId, userId });
      await ctx.db.insert("roomUserState", { roomId, userId, readSeq: 0, archived: false } as any);
      await ctx.db.insert("roomReceipts", { roomId, userId, vanishSeenAt: now - 10_000, seenVisibility: "public" } as any);
      await ctx.db.insert("userDevices", {
        userId, deviceId: `device-${n}`, platform: "ios", lastSeenAt: now, createdAt: now,
        ...(opts.notReady?.includes(n) ? {} : { whisperReady: true }),
      } as any);
    }
    return roomId;
  });
  return { t, u: users, roomId };
}

/** A second room both people are in, as a forward target. */
async function otherRoom(t: T, who: U) {
  return await t.run(async (ctx) => {
    const roomId = await ctx.db.insert("rooms", {
      name: "other", createdBy: who.userId, createdAt: Date.now(), isPrivate: true, memberCount: 1, lastSeq: 0,
    } as any);
    await ctx.db.insert("roomMembers", { roomId, userId: who.userId, joinedAt: 1, role: "owner" } as any);
    await ctx.db.insert("roomAccess", { roomId, userId: who.userId });
    await ctx.db.insert("roomUserState", { roomId, userId: who.userId, readSeq: 0, archived: false } as any);
    await ctx.db.insert("roomReceipts", { roomId, userId: who.userId, vanishSeenAt: 1 } as any);
    return roomId;
  });
}

const send = (t: T, who: U, roomId: any, content: string, extra: Record<string, any> = {}) =>
  t.mutation(api.messages.send, { ...as(who), roomId, content, ...extra } as any);

const rooms = async (t: T, who: U) => {
  const rows: any[] = await t.query(api.rooms.listUserRooms, as(who) as any);
  return rows.find((r) => r.name === "gossip");
};

const state = (t: T, roomId: any, who: U) =>
  t.run((ctx: any) =>
    ctx.db.query("roomUserState")
      .withIndex("by_room_user", (q: any) => q.eq("roomId", roomId).eq("userId", who.userId))
      .first(),
  );

/** Everything every public reader returns to [who], as one string. */
async function sweep(t: T, who: U, roomId: any, anchors: any[]) {
  const out: any[] = [];
  out.push(await t.query(api.messages.list, { ...view(who), roomId }));
  out.push(await t.query(api.messages.listBefore, { ...view(who), roomId, beforeTimestamp: Date.now() + 10_000 }));
  out.push(await t.query(api.messages.listAfter, { ...view(who), roomId, afterTimestamp: 0 }));
  for (const id of anchors) {
    out.push(await t.query(api.messages.listAround, { ...view(who), roomId, messageId: id }));
    out.push(await t.query(api.messages.getThreadPage, { ...view(who), roomId, rootId: id }));
    out.push(await t.query(api.messages.getReceiptTimes, { ...view(who), roomId, createdAt: Date.now(), messageId: id }));
  }
  out.push(await t.query(api.pins.listForRoom, { ...view(who), roomId }));
  out.push(await t.query(api.bookmarks.listForRoom, { ...as(who), roomId }));
  out.push(await t.query(api.mentions.pendingForRoom, { sessionToken: who.token, roomId }));
  out.push(await t.query(api.rooms.listUserRooms, as(who) as any));
  out.push(await t.query(api.roomContent.counts, { ...as(who), roomId }));
  out.push(await t.query(api.roomContent.listBucket, { ...as(who), roomId, bucket: "media" }));
  out.push(await t.query(api.roomContent.listLinks, { ...as(who), roomId }));
  out.push(await t.query(api.interactions.listForRoom, { ...view(who), roomId }));
  out.push(await t.query(api.interactions.stateForMessages, { ...view(who), messageIds: anchors }));
  out.push(await t.query(api.typing.getTypingUsers, { sessionToken: who.token, roomId, currentUserId: who.userId }));
  out.push(await t.query(api.typing.getTypingForUser, { ...as(who), roomIds: [roomId] }));
  out.push(await t.query(api.scheduledMessages.listForRoom, { ...as(who), roomId }));
  return JSON.stringify(out);
}

describe("the gate", () => {
  test("canSeeMessage: public for all, whisper for author and list only", () => {
    const m = { userId: "a", whisperTo: ["b", "c"] };
    expect(canSeeMessage("a", m)).toBe(true);
    expect(canSeeMessage("b", m)).toBe(true);
    expect(canSeeMessage("d", m)).toBe(false);
    expect(canSeeMessage(undefined, m)).toBe(false);
    expect(canSeeMessage("d", { userId: "a" })).toBe(true);
  });

  test("whispersAllowedFor: private groups on, public off, never in DMs or encrypted rooms", () => {
    expect(whispersAllowedFor({ name: "g", isPrivate: true })).toBe(true);
    expect(whispersAllowedFor({ name: "g", isPrivate: false })).toBe(false);
    expect(whispersAllowedFor({ name: "g", isPrivate: false, whispers: "on" })).toBe(true);
    expect(whispersAllowedFor({ name: "g", isPrivate: true, whispers: "off" })).toBe(false);
    expect(whispersAllowedFor({ name: "dm:regular:a:b", isPrivate: true, whispers: "on" })).toBe(false);
    expect(whispersAllowedFor({ name: "g", isPrivate: true, e2ee: 1 })).toBe(false);
  });

  test("push copy is localized and hides text when asked", () => {
    expect(whisperLine("en", "Ayşe", "hi")).toBe("Ayşe whispered: hi");
    expect(whisperLine("tr", "Ayşe", "selam")).toBe("Ayşe fısıldadı: selam");
    expect(whisperLine("de", "Ayşe", null)).toBe("New whisper");
  });
});

describe("leak matrix", () => {
  test("outsiders see nothing of a whisper, its reply, reaction, edit, scheduled copy or delete", async () => {
    const { t, u, roomId } = await setup();
    const pub = await send(t, u.a, roomId, "hello everyone");
    await t.mutation(api.messages.markRoomRead, { ...as(u.d), roomId });

    const baselines = new Map<string, any>();
    for (const who of [u.d, u.e, u.f]) baselines.set(who.userId, await rooms(t, who));
    const baseline = baselines.get(u.d.userId);
    const baseSweep = await sweep(t, u.d, roomId, [pub]);

    const w1 = await send(t, u.a, roomId, "SECRETONE about d", { whisperTo: [u.b.userId, u.c.userId] });
    const w2 = await send(t, u.c, roomId, "SECRETREPLY agreed", {
      whisperTo: [u.a.userId, u.b.userId], replyToId: w1,
    });
    await t.mutation(api.reactions.addReaction, { ...as(u.b), messageId: w1, emoji: "🔥" });
    await t.mutation(api.messages.editMessage, { ...as(u.a), messageId: w1, content: "SECRETEDIT about d" });
    await t.mutation(api.bookmarks.save, { ...as(u.b), messageId: w1 });
    const sched = await t.mutation(api.scheduledMessages.schedule, {
      ...as(u.a), roomId, content: "SECRETLATER", delayMs: 120_000, clientId: "s1",
      whisperTo: [u.b.userId],
    } as any);
    const w3 = await t.mutation(api.scheduledMessages.sendNow, { ...as(u.a), id: sched } as any);
    const thread = await send(t, u.b, roomId, "SECRETTHREAD", { whisperTo: [u.a.userId], replyToId: pub });
    await t.mutation(api.typing.setTyping, { ...as(u.a), roomId, whisperTo: [u.b.userId] });
    const poll = await t.mutation(api.interactions.create, {
      ...as(u.a), roomId, kind: "poll", prompt: "SECRETPOLL?", labels: ["x", "y"],
      whisperTo: [u.b.userId],
    } as any);

    const ids = [w1, w2, w3, thread, poll];
    const secrets = ["SECRET", ...ids.map(String)];
    for (const who of [u.d, u.e, u.f]) {
      const after = await sweep(t, who, roomId, [pub, ...ids]);
      for (const s of secrets) expect(after, `${s} leaked to an outsider`).not.toContain(s);
      const row = await rooms(t, who);
      const was = baselines.get(who.userId);
      expect(row).toMatchObject({
        lastMessage: was.lastMessage,
        lastMessageTime: was.lastMessageTime,
        unreadCount: was.unreadCount,
      });
      expect(row.lastMessageWhisper).toBeUndefined();
      const badge: any = await t.run((ctx) => badgeTotalFor({ db: ctx.db } as any, who.userId));
      expect(badge.total).toBe(was.unreadCount);
    }
    // d's sweep, apart from the room list, is exactly the baseline.
    expect(JSON.parse(await sweep(t, u.d, roomId, [pub]))[0]).toEqual(JSON.parse(baseSweep)[0]);

    // Mutating calls on a whisper id look like a missing message.
    const other = await otherRoom(t, u.d);
    for (const who of [u.d]) {
      await expect(t.mutation(api.reactions.addReaction, { ...as(who), messageId: w1, emoji: "👀" }))
        .rejects.toThrow("MESSAGE_NOT_FOUND");
      await expect(t.mutation(api.bookmarks.save, { ...as(who), messageId: w1 }))
        .rejects.toThrow("MESSAGE_NOT_FOUND");
      await expect(t.mutation(api.messages.forwardToRoom, {
        ...as(who), sourceRoomId: roomId, targetRoomId: other, messageIds: [w1],
      } as any)).resolves.toMatchObject({ forwarded: 0, refused: 1 });
      expect(await t.mutation(api.messages.openViewOnce, { ...as(who), messageId: w1 })).toEqual({ gone: true });
    }

    // The people on the list do see it, once, with the list.
    const bList: any[] = await t.query(api.messages.list, { ...view(u.b), roomId });
    const seen = bList.find((m) => String(m._id) === String(w1));
    expect(seen.content).toBe("SECRETEDIT about d");
    expect(seen.whisperTo.map(String)).toEqual([u.b.userId, u.c.userId].map(String).sort());
    expect(bList.some((m) => String(m._id) === String(w2))).toBe(true);
    // Thread of the public root: the whisper reply shows to its list only.
    const th: any = await t.query(api.messages.getThreadPage, { ...view(u.a), roomId, rootId: pub });
    expect(th.messages.map((m: any) => String(m._id))).toContain(String(thread));
    const thOut: any = await t.query(api.messages.getThreadPage, { ...view(u.e), roomId, rootId: pub });
    expect(thOut.messages.map((m: any) => String(m._id))).not.toContain(String(thread));

    // Delete, then re-check the outsiders.
    await t.mutation(api.messages.deleteMessage, { ...as(u.a), messageId: w1 });
    for (const who of [u.d, u.e, u.f]) {
      expect(await rooms(t, who)).toMatchObject({
        lastMessage: baseline.lastMessage, lastMessageTime: baseline.lastMessageTime,
      });
    }
  });

  test("a whisper to a person never reaches the room doc", async () => {
    const { t, u, roomId } = await setup();
    await send(t, u.a, roomId, "public one");
    const before: any = await t.run((ctx) => ctx.db.get(roomId));
    await send(t, u.a, roomId, "psst", { whisperTo: [u.b.userId] });
    const after: any = await t.run((ctx) => ctx.db.get(roomId));
    for (const k of ["lastMessage", "lastMessageTime", "lastMessageSenderId", "lastSeq", "alertBurstAt", "lastEveryoneSeq"]) {
      expect(after[k], k).toEqual(before[k]);
    }
    const rows: any[] = await t.run((ctx) => ctx.db.query("messages").collect());
    const w = rows.find((m) => m.content === "psst");
    expect(w.seq).toBeUndefined();
    expect(w.galleryBucket).toBeUndefined();
    expect(w.hasLink).toBeUndefined();
  });
});

describe("counters", () => {
  test("send, read, edit and delete keep whisperUnread and whisperLast exact", async () => {
    const { t, u, roomId } = await setup();
    const w1 = await send(t, u.a, roomId, "one", { whisperTo: [u.b.userId, u.c.userId] });
    const w2 = await send(t, u.a, roomId, "two", { whisperTo: [u.b.userId] });

    let sb: any = await state(t, roomId, u.b);
    expect(sb.whisperUnread).toBe(2);
    expect(sb.whisperLast.text).toBe("two");
    expect((await state(t, roomId, u.c) as any).whisperUnread).toBe(1);
    expect((await state(t, roomId, u.a) as any).whisperUnread).toBeUndefined();
    expect((await state(t, roomId, u.a) as any).whisperLast.text).toBe("two");
    expect((await state(t, roomId, u.d) as any).whisperLast).toBeUndefined();

    // The list row: preview, whisper flag, unread.
    const row = await rooms(t, u.b);
    expect(row).toMatchObject({ lastMessage: "two", lastMessageWhisper: true, unreadCount: 2, whispersAllowed: true });
    expect(await t.run((ctx) => badgeTotalFor({ db: ctx.db } as any, u.b.userId))).toMatchObject({ total: 2 });

    // Edit moves the preview of the newest only.
    await t.mutation(api.messages.editMessage, { ...as(u.a), messageId: w2, content: "two!" });
    expect(((await state(t, roomId, u.b)) as any).whisperLast.text).toBe("two!");
    await t.mutation(api.messages.editMessage, { ...as(u.a), messageId: w1, content: "one!" });
    expect(((await state(t, roomId, u.b)) as any).whisperLast.text).toBe("two!");

    // Delete the newest: b falls back to "one!", unread goes down by one.
    await t.mutation(api.messages.deleteMessage, { ...as(u.a), messageId: w2 });
    sb = await state(t, roomId, u.b);
    expect(sb.whisperLast.text).toBe("one!");
    expect(sb.whisperUnread).toBe(1);
    // Delete the last one: cleared.
    await t.mutation(api.messages.deleteMessage, { ...as(u.a), messageId: w1 });
    sb = await state(t, roomId, u.b);
    expect(sb.whisperLast).toBeUndefined();
    expect(sb.whisperUnread ?? 0).toBe(0);
    expect(((await state(t, roomId, u.c)) as any).whisperLast).toBeUndefined();

    // Read zeroes it.
    await send(t, u.a, roomId, "three", { whisperTo: [u.b.userId] });
    expect(((await state(t, roomId, u.b)) as any).whisperUnread).toBe(1);
    await t.mutation(api.messages.markRoomRead, { ...as(u.b), roomId });
    sb = await state(t, roomId, u.b);
    expect(sb.whisperUnread ?? 0).toBe(0);
    expect((await rooms(t, u.b)).unreadCount).toBe(0);
  });

  test("concurrent whispers to the same person all count", async () => {
    const { t, u, roomId } = await setup();
    await Promise.all(
      ["1", "2", "3", "4"].map((n) => send(t, u.a, roomId, `w${n}`, { whisperTo: [u.b.userId] })),
    );
    expect(((await state(t, roomId, u.b)) as any).whisperUnread).toBe(4);
  });

  test("a whisper counted before the room is read shows in the unread scan fallback only once", async () => {
    const { t, u, roomId } = await setup();
    await send(t, u.a, roomId, "public");
    await send(t, u.a, roomId, "private", { whisperTo: [u.b.userId] });
    expect((await rooms(t, u.b)).unreadCount).toBe(2);
    expect((await rooms(t, u.d)).unreadCount).toBe(1);
  });
});

describe("guard refusals", () => {
  test("every WHISPER_* code", async () => {
    const { t, u, roomId } = await setup({ notReady: ["e"] });
    const ids = (...x: U[]) => x.map((y) => y.userId);
    const refuses = (p: Promise<any>, code: string) => expect(p).rejects.toThrow(code);

    // Not ready (an old build on one of the devices).
    await refuses(send(t, u.a, roomId, "x", { whisperTo: ids(u.e) }), `WHISPER_NOT_READY:${u.e.userId}`);
    // Not a member.
    const stranger = await signUp(t, "stranger");
    await refuses(send(t, u.a, roomId, "x", { whisperTo: ids(stranger) }), `WHISPER_NOT_MEMBER:${stranger.userId}`);
    // Blocked either way.
    await t.run((ctx) => ctx.db.insert("blocks", { userId: u.c.userId, blockedUserId: u.a.userId, createdAt: 1 } as any));
    await refuses(send(t, u.a, roomId, "x", { whisperTo: ids(u.c) }), `WHISPER_BLOCKED:${u.c.userId}`);
    // @everyone.
    await refuses(
      send(t, u.a, roomId, "@everyone x", { whisperTo: ids(u.b), mentionsEveryone: true }),
      "WHISPER_NO_EVERYONE",
    );
    // Empty list is refused, never sent in public.
    await refuses(send(t, u.a, roomId, "x", { whisperTo: [] }), "WHISPER_NOT_ALLOWED");
    await refuses(send(t, u.a, roomId, "x", { whisperTo: ids(u.a) }), "WHISPER_NOT_ALLOWED");

    // Replies: public reply to a whisper, and widening one.
    const w = await send(t, u.a, roomId, "inside", { whisperTo: ids(u.b, u.d) });
    await refuses(send(t, u.b, roomId, "oops", { replyToId: w }), "WHISPER_REPLY_PUBLIC");
    await refuses(send(t, u.b, roomId, "wider", { replyToId: w, whisperTo: ids(u.d, u.f) }), "WHISPER_REPLY_WIDENS");
    // Narrowing, and including the author, is fine.
    await send(t, u.b, roomId, "narrow", { replyToId: w, whisperTo: ids(u.a) });
    await send(t, u.b, roomId, "narrow2", { replyToId: w, whisperTo: ids(u.d) });

    // Pin and forward.
    await refuses(t.mutation(api.pins.pin, { ...as(u.a), messageId: w }), "WHISPER_NO_PIN");
    await refuses(
      t.mutation(api.messages.forwardToRoom, {
        ...as(u.a), sourceRoomId: roomId, targetRoomId: await otherRoom(t, u.a), messageIds: [w],
      } as any),
      "WHISPER_NO_FORWARD",
    );

    // Too many: refused before anything is read, so no 34-person room is needed.
    const room = { name: "g", isPrivate: true, memberCount: 40 };
    const fake = Array.from({ length: 33 }, (_, i) => `user${i}`);
    await expect(
      t.run((ctx) =>
        guardWhisper(ctx, {
          room, roomId, userId: u.a.userId, whisperTo: fake, parent: null,
          mentionsEveryone: undefined, msgType: "text",
        }),
      ),
    ).rejects.toThrow("WHISPER_TOO_MANY");
  });

  test("not allowed: switched off, public room, DM-sized room, encrypted room, unknown list", async () => {
    const { t, u, roomId } = await setup();
    await t.mutation(api.rooms.setWhispersAllowed, { ...as(u.a), roomId, allowed: false });
    await expect(send(t, u.a, roomId, "x", { whisperTo: [u.b.userId] })).rejects.toThrow("WHISPER_NOT_ALLOWED");
    expect((await rooms(t, u.a)).whispersAllowed).toBe(false);
    // Non-admins cannot flip it.
    await expect(t.mutation(api.rooms.setWhispersAllowed, { ...as(u.b), roomId, allowed: true })).rejects.toThrow();
    await t.mutation(api.rooms.setWhispersAllowed, { ...as(u.a), roomId, allowed: true });
    await send(t, u.a, roomId, "now fine", { whisperTo: [u.b.userId] });

    // A room of two.
    const two = await setup({ names: ["p", "q"] });
    await expect(send(two.t, two.u.p, two.roomId, "x", { whisperTo: [two.u.q.userId] })).rejects.toThrow("WHISPER_NOT_ALLOWED");

    // Encrypted.
    await t.run((ctx) => ctx.db.patch(roomId, { e2ee: 1 } as any));
    await expect(send(t, u.a, roomId, "x", { whisperTo: [u.b.userId] })).rejects.toThrow("WHISPER_E2EE");
  });

  test("old-build simulation: no readiness flag means not pickable and a public reply is refused", async () => {
    const { t, u, roomId } = await setup({ notReady: ["c"] });
    const cand: any = await t.query(api.whispers.candidates, { ...tok(u.a), roomId });
    expect(cand).toMatchObject({ allowed: true, max: 32 });
    expect(cand.people.find((p: any) => p.userId === u.c.userId).ready).toBe(false);
    expect(cand.people.find((p: any) => p.userId === u.b.userId).ready).toBe(true);
    expect(cand.people.some((p: any) => p.userId === u.a.userId)).toBe(false);
    await expect(send(t, u.a, roomId, "x", { whisperTo: [u.c.userId] })).rejects.toThrow("WHISPER_NOT_READY");
    // The old build marks itself ready by upgrading: markDeviceReady is idempotent.
    await t.mutation(api.whispers.markDeviceReady, { ...tok(u.c), deviceId: "device-c" });
    await t.mutation(api.whispers.markDeviceReady, { ...tok(u.c), deviceId: "device-c" });
    await send(t, u.a, roomId, "x", { whisperTo: [u.c.userId] });
    // A second, unready device in use this week flips it back.
    const day = 24 * 3600 * 1000;
    await t.run(async (ctx) => {
      await ctx.db.insert("userDevices", { userId: u.c.userId, deviceId: "old-ipad", platform: "ios", lastSeenAt: Date.now(), createdAt: 1 } as any);
      await ctx.db.insert("sessions", { userId: u.c.userId, tokenHash: "old-ipad-hash", deviceId: "old-ipad", createdAt: 1, lastSeenAt: Date.now() } as any);
    });
    await expect(send(t, u.a, roomId, "y", { whisperTo: [u.c.userId] })).rejects.toThrow("WHISPER_NOT_READY");
    // ...unless it has not been used for over 7 days, even with its session still live.
    await t.run(async (ctx) => {
      const s = await ctx.db.query("sessions").withIndex("by_token_hash", (q) => q.eq("tokenHash", "old-ipad-hash")).first();
      await ctx.db.patch(s!._id, { lastSeenAt: Date.now() - 8 * day });
    });
    await send(t, u.a, roomId, "z", { whisperTo: [u.c.userId] });
  });

  test("phones no longer in use do not block someone on the latest build", async () => {
    // The Dec 2026 report: a ready current iPhone, plus a reinstall from 18
    // days ago and an old phone from 39, both still signed in.
    const { t, u, roomId } = await setup();
    const day = 24 * 3600 * 1000;
    await t.run(async (ctx) => {
      for (const [id, age] of [["reinstall", 18], ["old-phone", 39]] as const) {
        const at = Date.now() - age * day;
        await ctx.db.insert("userDevices", { userId: u.c.userId, deviceId: id, platform: "ios", lastSeenAt: at, createdAt: at } as any);
        await ctx.db.insert("sessions", { userId: u.c.userId, tokenHash: `${id}-hash`, deviceId: id, createdAt: at, lastSeenAt: at } as any);
      }
    });
    const cand: any = await t.query(api.whispers.candidates, { ...tok(u.a), roomId });
    expect(cand.people.find((p: any) => p.userId === u.c.userId).ready).toBe(true);
    await send(t, u.a, roomId, "hi", { whisperTo: [u.c.userId] });
  });

  test("a live session with no device row makes the person not ready", async () => {
    const { t, u, roomId } = await setup();
    await send(t, u.a, roomId, "fine", { whisperTo: [u.c.userId] });
    // A web tab that never registered a device row: whatever build it runs
    // never said it draws whispers.
    const now = Date.now();
    await t.run((ctx) =>
      ctx.db.insert("sessions", { userId: u.c.userId, tokenHash: "web-tab-hash", deviceId: "web-tab", createdAt: now, lastSeenAt: now } as any),
    );
    await expect(send(t, u.a, roomId, "x", { whisperTo: [u.c.userId] })).rejects.toThrow("WHISPER_NOT_READY");
    // markDeviceReady says false while there is no row to mark...
    expect(await t.mutation(api.whispers.markDeviceReady, { ...tok(u.c), deviceId: "web-tab" })).toBe(false);
    // ...and true once the context sync has written one.
    await t.run((ctx) =>
      ctx.db.insert("userDevices", { userId: u.c.userId, deviceId: "web-tab", platform: "web", lastSeenAt: now, createdAt: now } as any),
    );
    expect(await t.mutation(api.whispers.markDeviceReady, { ...tok(u.c), deviceId: "web-tab" })).toBe(true);
    await send(t, u.a, roomId, "y", { whisperTo: [u.c.userId] });
    // A session idle past the readiness window no longer counts.
    await t.run(async (ctx) => {
      await ctx.db.insert("sessions", { userId: u.c.userId, tokenHash: "stale-hash", deviceId: "stale", createdAt: 1, lastSeenAt: 1 } as any);
    });
    await send(t, u.a, roomId, "z", { whisperTo: [u.c.userId] });
  });

  test("candidates leave out blocked people in both directions", async () => {
    const { t, u, roomId } = await setup();
    await t.run(async (ctx) => {
      await ctx.db.insert("blocks", { userId: u.a.userId, blockedUserId: u.b.userId, createdAt: 1 } as any);
      await ctx.db.insert("blocks", { userId: u.c.userId, blockedUserId: u.a.userId, createdAt: 1 } as any);
    });
    const cand: any = await t.query(api.whispers.candidates, { ...tok(u.a), roomId });
    const got = cand.people.map((p: any) => p.userId);
    expect(got).not.toContain(u.b.userId);
    expect(got).not.toContain(u.c.userId);
    expect(got).toContain(u.d.userId);
    // An outsider to the room gets nothing.
    const out = await signUp(t, "zed");
    expect(await t.query(api.whispers.candidates, { ...tok(out), roomId })).toMatchObject({ allowed: false, people: [] });
  });
});

describe("typing and receipts", () => {
  test("a whisper's typing row is for the list only, and switching mode takes effect at once", async () => {
    const { t, u, roomId } = await setup();
    await t.mutation(api.typing.setTyping, { ...as(u.a), roomId });
    const typers = (who: U) => t.query(api.typing.getTypingUsers, { sessionToken: who.token, roomId, currentUserId: who.userId });
    expect(((await typers(u.d)) as any[]).length).toBe(1);
    // Immediately switch to whisper mode (inside the refresh throttle window).
    await t.mutation(api.typing.setTyping, { ...as(u.a), roomId, whisperTo: [u.b.userId] });
    expect(((await typers(u.d)) as any[]).length).toBe(0);
    const forB: any[] = (await typers(u.b)) as any[];
    expect(forB.length).toBe(1);
    expect(forB[0].whisper).toBe(true);
    const list: any = await t.query(api.typing.getTypingForUser, { ...as(u.b), roomIds: [roomId] });
    expect(list.whisperRooms).toEqual([String(roomId)]);
    expect((await t.query(api.typing.getTypingForUser, { ...as(u.d), roomIds: [roomId] }) as any).rooms).toEqual({});
  });

  test("receipt times for a whisper only name its list", async () => {
    const { t, u, roomId } = await setup();
    const w = await send(t, u.a, roomId, "psst", { whisperTo: [u.b.userId, u.c.userId] });
    const at: number = ((await t.run((ctx) => ctx.db.get(w))) as any).createdAt;
    for (const who of [u.b, u.d, u.e]) {
      await t.mutation(api.messages.markRoomRead, { ...as(who), roomId, upTo: at + 1 });
    }
    const asA: any[] = await t.query(api.messages.getReceiptTimes, { ...view(u.a), roomId, createdAt: at });
    const subjects = asA.map((r) => String(r.userId)).sort();
    expect(subjects).toEqual([u.b.userId, u.c.userId].map(String).sort());
    // Without the id the server finds the whisper by its time.
    const withId: any[] = await t.query(api.messages.getReceiptTimes, { ...view(u.a), roomId, createdAt: at, messageId: w });
    expect(withId.map((r) => String(r.userId)).sort()).toEqual(subjects);
    // An outsider asking about that time gets nothing.
    expect(await t.query(api.messages.getReceiptTimes, { ...view(u.d), roomId, createdAt: at })).toEqual([]);
  });
});

describe("mentions and push plans", () => {
  test("a mention inside a whisper reaches the list only, and only list members can be named", async () => {
    const { t, u, roomId } = await setup();
    await send(t, u.a, roomId, "hey @b and @d", {
      whisperTo: [u.b.userId], mentionedUserIds: [u.b.userId, u.d.userId],
    });
    const mb: any = await t.query(api.mentions.pendingForRoom, { sessionToken: u.b.token, roomId });
    expect(mb.items.length).toBe(1);
    const md: any = await t.query(api.mentions.pendingForRoom, { sessionToken: u.d.token, roomId });
    expect(md.items.length).toBe(0);
    expect((await rooms(t, u.b)).hasMention).toBe(true);
    expect((await rooms(t, u.d)).hasMention).toBe(false);
  });

  test("getMemberIds narrows to the list", async () => {
    const { t, u, roomId } = await setup();
    const r: any = await t.query(internal.rooms.getMemberIds, {
      roomId, excludeUserId: u.a.userId, onlyUserIds: [u.b.userId, u.c.userId],
    });
    expect(r.members.map((m: any) => String(m.userId)).sort()).toEqual([u.b.userId, u.c.userId].map(String).sort());
  });
});

describe("scheduled whispers and view-once", () => {
  test("a scheduled whisper keeps its list and is released through the guard", async () => {
    const { t, u, roomId } = await setup();
    const id = await t.mutation(api.scheduledMessages.schedule, {
      ...as(u.a), roomId, content: "later", delayMs: 60_000, clientId: "k", whisperTo: [u.b.userId],
    } as any);
    const row: any = await t.run((ctx) => ctx.db.get(id as any));
    expect(row.whisperTo.map(String)).toEqual([String(u.b.userId)]);
    // b becomes unready before it goes out: the release is refused like any send.
    await t.run(async (ctx) => {
      const d = await ctx.db.query("userDevices").withIndex("by_device", (q) => q.eq("deviceId", "device-b")).first();
      await ctx.db.patch(d!._id, { whisperReady: undefined });
    });
    await expect(t.mutation(api.scheduledMessages.sendNow, { ...as(u.a), id } as any)).rejects.toThrow("WHISPER_NOT_READY");
  });

  test("view-once counts the list, not the room", async () => {
    const { t, u, roomId } = await setup();
    const file = await t.run((ctx) => ctx.storage.store(new Blob([new Uint8Array(64)], { type: "image/jpeg" })));
    const id = await send(t, u.a, roomId, "", {
      type: "image", mediaStorageId: file, viewOnce: true, whisperTo: [u.b.userId, u.c.userId],
    });
    const m: any = await t.run((ctx) => ctx.db.get(id));
    expect(m.viewOnceRecipients).toBe(2);
    expect(m.galleryBucket).toBeUndefined();
    expect(await t.mutation(api.messages.openViewOnce, { ...as(u.d), messageId: id })).toEqual({ gone: true });
    expect(await t.mutation(api.messages.openViewOnce, { ...as(u.b), messageId: id })).toHaveProperty("nonce");
    // Its file does not open for an outsider either.
    expect(await t.query(api.files.getFileUrl, { ...tok(u.d), storageId: file })).toBeNull();
  });
});

describe("public cursors never reveal a whisper", () => {
  const snap = async (t: T, who: U, roomId: any, at: number) => {
    const moves: any[] = await t.run((ctx: any) => ctx.db.query("receiptMoves").collect());
    return JSON.stringify({
      readState: await t.query(api.messages.getReadState, { ...view(who), roomId }),
      times: await t.query(api.messages.getReceiptTimes, { ...view(who), roomId, createdAt: at }),
      moves: moves.map((m: any) => ({ ...m, _id: 0, _creationTime: 0 })),
    });
  };

  test("a recipient reading or receiving a whisper changes nothing an outsider can read", async () => {
    const { t, u, roomId } = await setup();
    const pub = await send(t, u.a, roomId, "public");
    const pubAt: number = ((await t.run((ctx: any) => ctx.db.get(pub))) as any).createdAt;
    for (const who of [u.b, u.c]) await t.mutation(api.messages.markRoomRead, { ...as(who), roomId });
    const base = await snap(t, u.d, roomId, pubAt);

    const w = await send(t, u.a, roomId, "psst", { whisperTo: [u.b.userId, u.c.userId] });
    const wAt: number = ((await t.run((ctx: any) => ctx.db.get(w))) as any).createdAt;
    // b reads with no bound, c reads exactly up to the whisper, both get a push delivery proof.
    await t.mutation(api.messages.markRoomRead, { ...as(u.b), roomId });
    await t.mutation(api.messages.markRoomRead, { ...as(u.c), roomId, upTo: wAt });
    await t.mutation(internal.messages.markDeliveredByPush, { roomId, userId: u.b.userId, upTo: wAt });
    await t.mutation(api.messages.markRoomDelivered, { ...as(u.c), roomId, upTo: wAt });

    expect(await snap(t, u.d, roomId, pubAt)).toBe(base);
    expect(await snap(t, u.d, roomId, wAt)).toBe(await snap(t, u.e, roomId, wAt));
    // Privately the read did land: unread is zero and the cursor is on the whisper.
    expect(((await state(t, roomId, u.b)) as any).whisperUnread ?? 0).toBe(0);
    expect(((await state(t, roomId, u.c)) as any).readAt).toBe(wAt);
    const rc: any = await t.run((ctx: any) =>
      ctx.db.query("roomReceipts").withIndex("by_room_user", (q: any) => q.eq("roomId", roomId).eq("userId", u.c.userId)).first());
    expect(rc.lastReadAt).toBeLessThan(wAt);
    expect(rc.lastDeliveredAt).toBeLessThan(wAt);
  });

  test("whispers:seen counts per message, author only, ids deduped and capped", async () => {
    const { t, u, roomId } = await setup();
    const w1 = await send(t, u.a, roomId, "one", { whisperTo: [u.b.userId, u.c.userId] });
    const w2 = await send(t, u.a, roomId, "two", { whisperTo: [u.b.userId] });
    const pub = await send(t, u.a, roomId, "public");
    const seen = (who: U, ids: any[]) => t.query(api.whispers.seen, { ...tok(who), roomId, messageIds: ids });

    expect(await seen(u.a, [w1, w2, pub])).toEqual([
      { messageId: w1, seen: 0, of: 2 },
      { messageId: w2, seen: 0, of: 1 },
    ]);
    await t.mutation(api.messages.markRoomRead, { ...as(u.b), roomId });
    expect(await seen(u.a, [w1, w2])).toEqual([
      { messageId: w1, seen: 1, of: 2 },
      { messageId: w2, seen: 1, of: 1 },
    ]);
    await t.mutation(api.messages.markRoomRead, { ...as(u.c), roomId });
    expect((await seen(u.a, [w1]))[0]).toMatchObject({ seen: 2, of: 2 });

    // Not the author's: ignored, whether recipient, outsider, or sender of someone else's.
    expect(await seen(u.b, [w1, w2])).toEqual([]);
    expect(await seen(u.d, [w1])).toEqual([]);
    // Result carries no times or people.
    expect(Object.keys((await seen(u.a, [w1]))[0]).sort()).toEqual(["messageId", "of", "seen"]);

    // getReceiptTimes for a whisper: the author gets who, with no real time; others get [].
    const at: number = ((await t.run((ctx: any) => ctx.db.get(w1))) as any).createdAt;
    const mine: any[] = await t.query(api.messages.getReceiptTimes, { ...view(u.a), roomId, createdAt: at, messageId: w1 });
    expect(mine.map((r) => String(r.userId)).sort()).toEqual([u.b.userId, u.c.userId].map(String).sort());
    expect(mine.every((r) => r.deliveredAt === null)).toBe(true);
    for (const who of [u.b, u.c, u.d]) {
      expect(await t.query(api.messages.getReceiptTimes, { ...view(who), roomId, createdAt: at, messageId: w1 })).toEqual([]);
    }
  });
});
