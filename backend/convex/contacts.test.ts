import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import { api } from "./_generated/api";
import { contactKey, isUsableEmail, normalizeEmail } from "./contactKeysCore";
import { internalMutation } from "./dbHooks";
import schema from "./schema";

/** Contact sync: mutual opt-in, verified emails only, nothing stored about contacts. */
const makeT = () => convexTest(schema);
type T = ReturnType<typeof makeT>;

async function signUp(t: T, username: string) {
  return await t.mutation(api.auth.signup, {
    username,
    name: username,
    passwordHash: `hash-${username}`,
    recoveryKeyHash: `recovery-${username}`,
    deviceId: `device-${username}`,
  });
}
const as = (u: { token: string }) => ({ sessionToken: u.token }) as any;

/** Runs [fn] with the hooked db, as every real mutation does. */
const hooked = (t: T, fn: (db: any) => Promise<any>) =>
  t.mutation(internalMutation({ args: {}, handler: (ctx) => fn(ctx.db) }) as any, {});

const link = (t: T, userId: any, provider: string, email?: string, extra: object = {}) =>
  hooked(t, (db) =>
    db.insert("socialIdentities", {
      provider,
      subject: `${provider}-${userId}`,
      userId,
      email,
      emailVerified: true,
      createdAt: 1,
      lastUsedAt: 1,
      ...extra,
    }),
  );
const rows = (t: T) => t.run((ctx) => ctx.db.query("contactKeys").collect());
const key = async (email: string) => (await contactKey(email))!;
const share = (t: T, u: any, on = true) =>
  t.mutation(api.contacts.setSharing, { ...as(u), on });
const find = async (t: T, u: any, ...emails: string[]) =>
  await t.mutation(api.contacts.match, {
    ...as(u),
    keys: await Promise.all(emails.map(key)),
  });

describe("the key", () => {
  // The same vectors are pinned in test/contacts/contact_key_test.dart.
  test("matches the app's, byte for byte", async () => {
    expect(await contactKey("ada.lovelace+work@googlemail.com")).toBe(
      "5ab4a99181d3dbf1dadba689c9a680c47b11a6c48d1d5676b17f819e571c4159",
    );
    expect(await contactKey(" Ada@Example.com ")).toBe(
      "eaf776011529b07d8098963a72e463ed48b7732011018c0b5a2719a20d5a9324",
    );
  });

  test("keeps dots and tags outside Gmail, refuses what is not an email", () => {
    expect(normalizeEmail("a.b+c@example.com")).toBe("a.b+c@example.com");
    for (const bad of ["", "@x.com", "a@", "nope", "a b@x.com", "+tag@gmail.com"]) {
      expect(normalizeEmail(bad)).toBeNull();
    }
  });

  test("only an email the provider checked counts", () => {
    const g = { provider: "google", email: "a@corp.com" };
    expect(isUsableEmail({ ...g, emailVerified: true })).toBe(true);
    expect(isUsableEmail({ ...g, emailVerified: false })).toBe(false);
    expect(isUsableEmail(g)).toBe(false);
    expect(isUsableEmail({ provider: "google", email: "a@gmail.com" })).toBe(true);
    expect(isUsableEmail({ provider: "apple", email: "a@icloud.com" })).toBe(true);
    expect(
      isUsableEmail({ provider: "apple", email: "x@privaterelay.appleid.com", isPrivateRelay: true }),
    ).toBe(false);
  });
});

test("finds somebody only when both share", async () => {
  const t = makeT();
  const a = await signUp(t, "murat");
  const b = await signUp(t, "zeynep");
  await link(t, b.userId, "google", "Zey.Nep@gmail.com");

  expect(await find(t, a, "zeynep@gmail.com")).toEqual({ sharing: false, people: [] });
  // On, though a password account cannot itself be found.
  expect(await share(t, a)).toEqual({ on: true, findable: false });
  expect((await find(t, a, "zeynep@gmail.com")).people).toEqual([]);

  expect(await share(t, b)).toEqual({ on: true, findable: true });
  const hit = await find(t, a, "zeynep@gmail.com", "nobody@gmail.com");
  expect(hit.people).toEqual([
    { key: await key("zeynep@gmail.com"), _id: b.userId, username: "zeynep", name: "zeynep" },
  ]);

  await share(t, b, false);
  expect((await find(t, a, "zeynep@gmail.com")).people).toEqual([]);
  expect((await rows(t)).map((r) => r.userId)).toEqual([a.userId]);
});

test("a block either way, a suspension or a child account hides the match", async () => {
  const t = makeT();
  const a = await signUp(t, "murat");
  const b = await signUp(t, "zeynep");
  await link(t, b.userId, "google", "z@gmail.com");
  await share(t, a);
  await share(t, b);
  const seen = async () => (await find(t, a, "z@gmail.com")).people.length;
  expect(await seen()).toBe(1);
  for (const [userId, blockedUserId] of [[a.userId, b.userId], [b.userId, a.userId]] as any[]) {
    const id = await t.run((ctx) => ctx.db.insert("blocks", { userId, blockedUserId, createdAt: 1 }));
    expect(await seen()).toBe(0);
    await t.run((ctx) => ctx.db.delete(id));
  }
  for (const patch of [{ suspendedAt: 1 }, { accountType: "child" }, { deletingAt: 1 }] as any[]) {
    await t.run((ctx) => ctx.db.patch(b.userId as any, patch));
    expect(await seen()).toBe(0);
    const undo = Object.fromEntries(Object.keys(patch).map((k) => [k, undefined]));
    await t.run((ctx) => ctx.db.patch(b.userId as any, undo));
  }
  expect(await seen()).toBe(1);
});

test("a child cannot turn it on", async () => {
  const t = makeT();
  const c = await signUp(t, "kid");
  await t.run((ctx) => ctx.db.patch(c.userId as any, { accountType: "child" } as any));
  await expect(share(t, c)).rejects.toThrow(/CONTACTS_NOT_ALLOWED/);
});

test("a hidden avatar stays hidden", async () => {
  const t = makeT();
  const a = await signUp(t, "murat");
  const b = await signUp(t, "zeynep");
  await link(t, b.userId, "google", "z@gmail.com");
  await share(t, a);
  await share(t, b);
  const pic = await t.run((ctx) => ctx.storage.store(new Blob(["x"])));
  await t.run((ctx) => ctx.db.patch(b.userId as any, { avatarStorageId: pic } as any));
  expect((await find(t, a, "z@gmail.com")).people[0].avatarStorageId).toBe(pic);
  await t.run((ctx) => ctx.db.patch(b.userId as any, { visibility: { avatar: "friends" } } as any));
  expect((await find(t, a, "z@gmail.com")).people[0].avatarStorageId).toBeUndefined();
});

test("linking and unlinking a sign-in moves the keys, only for who opted in", async () => {
  const t = makeT();
  const a = await signUp(t, "murat");
  await link(t, a.userId, "google", "m@gmail.com");
  expect(await rows(t)).toEqual([]);

  await share(t, a);
  const apple = await link(t, a.userId, "apple", "m@icloud.com");
  expect((await rows(t)).map((r) => r.key).sort()).toEqual(
    [await key("m@gmail.com"), await key("m@icloud.com")].sort(),
  );
  await hooked(t, (db) => db.delete(apple));
  expect((await rows(t)).map((r) => r.key)).toEqual([await key("m@gmail.com")]);
});

test("refuses an oversized call and a caller out of lookups for the day", async () => {
  const t = makeT();
  const a = await signUp(t, "murat");
  await share(t, a);
  await expect(
    t.mutation(api.contacts.match, { ...as(a), keys: Array(501).fill("x") }),
  ).rejects.toThrow(/TOO_MANY_KEYS/);
  for (let i = 0; i < 16; i++) await find(t, a, "z@gmail.com");
  await expect(find(t, a, "z@gmail.com")).rejects.toThrow(/RATE_LIMITED/);
});
