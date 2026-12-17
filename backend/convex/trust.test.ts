import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test } from "vitest";
import { api } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import schema from "./schema";
import { LIMITED_FRIEND_REQUESTS_PER_DAY, NEW_ACCOUNT_MS } from "./trust";

/**
 * The abuse guard (trust.ts), with the TRUST_GUARD_OFF switch the rest of the
 * suite runs under turned back off.
 */

beforeEach(() => {
  process.env.TRUST_GUARD_OFF = "0";
});
afterEach(() => {
  process.env.TRUST_GUARD_OFF = "1";
});

type T = ReturnType<typeof convexTest>;

const signUp = (t: T, username: string, deviceId = `device-${username}`) =>
  t.mutation(api.auth.signup, {
    username,
    name: username,
    passwordHash: `hash-${username}`,
    recoveryKeyHash: `recovery-${username}`,
    deviceId,
  });

/** Attaches a Google identity, and optionally ages the account past "new". */
async function link(t: T, userId: string, { old = false } = {}) {
  await t.run(async (ctx) => {
    const id = userId as Id<"users">;
    await ctx.db.insert("socialIdentities", {
      provider: "google",
      subject: `sub-${userId}`,
      userId: id,
      createdAt: Date.now(),
      lastUsedAt: Date.now(),
    });
    if (old) await ctx.db.patch(id, { createdAt: Date.now() - NEW_ACCOUNT_MS - 1000 });
  });
}

const createRoom = (t: T, me: { token: string; userId: string }, name: string, isPrivate: boolean) =>
  t.mutation(api.rooms.create, {
    sessionToken: me.token,
    userId: me.userId as any,
    name,
    isPrivate,
  });

async function sendFriendRequests(t: T, me: { token: string; userId: string }, n: number) {
  for (let i = 0; i < n; i++) {
    await signUp(t, `target${i}`);
    await t.mutation(api.friends.sendRequest, {
      sessionToken: me.token,
      userId: me.userId as any,
      friendUsername: `target${i}`,
    });
  }
}

describe("password-only account", () => {
  test("cannot create a public room, can create a private one", async () => {
    const t = convexTest(schema);
    const me = await signUp(t, "plain");
    await expect(createRoom(t, me, "lobby", false)).rejects.toThrow("SOCIAL_LINK_REQUIRED");
    await expect(createRoom(t, me, "hideout", true)).resolves.toBeTruthy();
  });

  test("cannot join a public room from Discover", async () => {
    const t = convexTest(schema);
    const owner = await signUp(t, "owner");
    await link(t, owner.userId, { old: true });
    const roomId = await createRoom(t, owner, "lobby", false);
    const me = await signUp(t, "plain");
    await expect(
      t.mutation(api.rooms.join, { sessionToken: me.token, userId: me.userId as any, roomId }),
    ).rejects.toThrow("SOCIAL_LINK_REQUIRED");
  });

  test("cannot send a message request", async () => {
    const t = convexTest(schema);
    const other = await signUp(t, "other");
    const me = await signUp(t, "plain");
    await expect(
      t.mutation(api.friends.createDirectRequest, {
        sessionToken: me.token,
        userId: me.userId as any,
        friendId: other.userId as any,
        roomType: "Regular Room",
        initialMessage: "hi",
      }),
    ).rejects.toThrow("SOCIAL_LINK_REQUIRED");
  });

  test("gets the smaller friend-request allowance", async () => {
    const t = convexTest(schema);
    const me = await signUp(t, "plain");
    await sendFriendRequests(t, me, LIMITED_FRIEND_REQUESTS_PER_DAY);
    await signUp(t, "onemore");
    await expect(
      t.mutation(api.friends.sendRequest, {
        sessionToken: me.token,
        userId: me.userId as any,
        friendUsername: "onemore",
      }),
    ).rejects.toThrow("RATE_LIMITED");
  });

  test("a device makes at most two in a day", async () => {
    const t = convexTest(schema);
    await signUp(t, "first", "same-device");
    await signUp(t, "second", "same-device");
    await expect(signUp(t, "third", "same-device")).rejects.toThrow("RATE_LIMITED");
  });
});

describe("social-linked account", () => {
  test("an established one has no gate and the normal allowance", async () => {
    const t = convexTest(schema);
    const me = await signUp(t, "linked");
    await link(t, me.userId, { old: true });
    await expect(createRoom(t, me, "lobby", false)).resolves.toBeTruthy();
    // Past the limited allowance without a refusal.
    await sendFriendRequests(t, me, LIMITED_FRIEND_REQUESTS_PER_DAY + 1);
  });

  test("a new one passes the gate but runs on the smaller allowance", async () => {
    const t = convexTest(schema);
    const me = await signUp(t, "fresh");
    await link(t, me.userId);
    await expect(createRoom(t, me, "lobby", false)).resolves.toBeTruthy();
    await sendFriendRequests(t, me, LIMITED_FRIEND_REQUESTS_PER_DAY);
    await signUp(t, "onemore");
    await expect(
      t.mutation(api.friends.sendRequest, {
        sessionToken: me.token,
        userId: me.userId as any,
        friendUsername: "onemore",
      }),
    ).rejects.toThrow("RATE_LIMITED");
  });
});
