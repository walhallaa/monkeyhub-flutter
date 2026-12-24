/**
 * Contact sync (docs/design/contact-sync.md): which of the people in my phone
 * are on MonkeyHub, if they also turned this on.
 *
 * The address book is matched and thrown away. The app sends hashes of the
 * emails it holds, never names or numbers, and nothing about them is stored.
 * No subscription and no cron: the app calls [match] when its address book
 * changed, and at most daily when somebody opens the page.
 */
import { v } from "convex/values";
import { mutation } from "./functions";
import { ACCOUNT_CHILD } from "./childGuard";
import { contactKeyRows, writeContactKeys } from "./contactKeysCore";
import { consume } from "./rateLimit";
import { isSystemAccount } from "./systemAccount";
import { levelOf } from "./visibility";

export const MAX_KEYS_PER_CALL = 500;
/** 16 calls of 500: four full syncs of the app's 2,000-email cap, and a slow way to probe. */
const MAX_MATCHES_PER_DAY = 16;
const DAY_MS = 24 * 60 * 60 * 1000;
const KEY_SHAPE = /^[0-9a-f]{64}$/;

function listed(user: any): boolean {
  return (
    !!user &&
    user.deletingAt === undefined &&
    user.suspendedAt === undefined &&
    user.ageRestrictedAt === undefined &&
    user.accountType !== ACCOUNT_CHILD &&
    !isSystemAccount(user)
  );
}

/**
 * Turns contact sync on or off for the account. `findable` is false when it is
 * on but there is no usable email, so others cannot find this person.
 */
export const setSharing = mutation({
  args: { on: v.boolean() },
  returns: v.object({ on: v.boolean(), findable: v.boolean() }),
  handler: async (ctx, { userId, on }) => {
    await consume(ctx, `contactshare:${userId}`, 20, 60 * 60 * 1000);
    const existing = await contactKeyRows(ctx.db, userId);
    if (!on) {
      for (const row of existing) await ctx.db.delete(row._id);
      return { on: false, findable: false };
    }
    if (!listed(await ctx.db.get(userId))) throw new Error("CONTACTS_NOT_ALLOWED");
    const keys = await writeContactKeys(ctx.db, userId, existing);
    return { on: true, findable: keys > 0 };
  },
});

/**
 * The accounts behind [keys], for a caller who shares too. `sharing: false`
 * means it was turned off on another device, and the app should follow.
 *
 * A mutation only because it is rate limited. Friendship is not returned: the
 * app already holds its friends and requests.
 */
export const match = mutation({
  args: { keys: v.array(v.string()) },
  returns: v.object({
    sharing: v.boolean(),
    people: v.array(
      v.object({
        key: v.string(),
        _id: v.id("users"),
        username: v.string(),
        name: v.string(),
        avatarStorageId: v.optional(v.id("_storage")),
      }),
    ),
  }),
  handler: async (ctx, { userId, keys }) => {
    if (keys.length > MAX_KEYS_PER_CALL) throw new Error("TOO_MANY_KEYS");
    if ((await contactKeyRows(ctx.db, userId)).length === 0) {
      return { sharing: false, people: [] };
    }
    if (!listed(await ctx.db.get(userId))) return { sharing: false, people: [] };
    await consume(ctx, `contactmatch:${userId}`, MAX_MATCHES_PER_DAY, DAY_MS);

    const people = [];
    for (const key of new Set(keys)) {
      if (!KEY_SHAPE.test(key)) continue;
      // Two accounts can hold one mailbox (Apple on one, Google on the other).
      const rows = await ctx.db
        .query("contactKeys")
        .withIndex("by_key", (q) => q.eq("key", key))
        .take(3);
      for (const row of rows) {
        if (row.userId === userId) continue;
        const user = await ctx.db.get(row.userId);
        if (!user || !listed(user)) continue;
        if (await blockedEitherWay(ctx, userId, row.userId)) continue;
        people.push({
          key,
          _id: user._id,
          username: user.username,
          name: user.name ?? user.username,
          // Friends' faces come from the app's own friends list.
          avatarStorageId:
            levelOf(user, "avatar") === "public" ? user.avatarStorageId : undefined,
        });
      }
    }
    return { sharing: true, people };
  },
});

async function blockedEitherWay(ctx: any, a: any, b: any): Promise<boolean> {
  for (const [from, to] of [[a, b], [b, a]]) {
    const row = await ctx.db
      .query("blocks")
      .withIndex("by_pair", (q: any) => q.eq("userId", from).eq("blockedUserId", to))
      .first();
    if (row) return true;
  }
  return false;
}
