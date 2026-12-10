import { convexTest } from "convex-test";
import { expect, test } from "vitest";
import { api } from "./_generated/api";
import schema from "./schema";

/**
 * A highlight can carry a link with the preview its author's device built.
 * Strings are capped like a message's, a non-http url is refused, a link alone
 * is enough to post, and builds that predate `link` read its url as the
 * caption so a link-only highlight is never an empty card for them.
 */

async function signUp(t: ReturnType<typeof convexTest>, username: string) {
  const u = await t.mutation(api.auth.signup, {
    username,
    name: username,
    passwordHash: `hash-${username}`,
    recoveryKeyHash: `recovery-${username}`,
    deviceId: `device-${username}`,
  });
  return { ...u, username };
}

const as = (who: any) => ({ sessionToken: who.token, userId: who.userId as any });
const URL_ = "https://www.reddit.com/r/aww/comments/abc/cat/";

async function friends(t: ReturnType<typeof convexTest>) {
  const author = await signUp(t, "author");
  const friend = await signUp(t, "friend");
  await t.mutation(api.friends.sendRequest, { ...as(author), friendUsername: "friend" });
  await t.mutation(api.friends.acceptRequest, {
    ...as(friend),
    requesterId: author.userId as any,
  });
  return { author, friend };
}

test("a link alone posts, capped, and reaches a friend with its url as the old-build caption", async () => {
  const t = convexTest(schema);
  const { author, friend } = await friends(t);
  const momentId = await t.mutation(api.feed.post, {
    ...as(author),
    dayKey: "2026-12-10",
    link: {
      url: `  ${URL_} `,
      title: "T".repeat(900),
      description: "D".repeat(900),
      siteName: "  reddit  ",
    },
  } as any);
  const row: any = await t.run((ctx: any) => ctx.db.get(momentId));
  expect(row.link.url).toBe(URL_);
  expect(row.link.title).toHaveLength(300);
  expect(row.link.description).toHaveLength(500);
  expect(row.link.siteName).toBe("reddit");
  expect(row.caption).toBeUndefined();

  const seen: any = await t.query(api.feed.moment, { ...as(friend), momentId });
  expect(seen.link.url).toBe(URL_);
  expect(seen.caption).toBe(URL_);
});

test("a caption of its own is shipped as written next to the link", async () => {
  const t = convexTest(schema);
  const { author, friend } = await friends(t);
  const momentId = await t.mutation(api.feed.post, {
    ...as(author),
    dayKey: "2026-12-10",
    caption: "look at this cat",
    link: { url: URL_ },
  } as any);
  const seen: any = await t.query(api.feed.moment, { ...as(friend), momentId });
  expect(seen.caption).toBe("look at this cat");
  expect(seen.link).toEqual({ url: URL_ });
});

test("a link that is not http(s) is refused", async () => {
  const t = convexTest(schema);
  const author = await signUp(t, "author");
  for (const url of ["javascript:alert(1)", "ftp://x.y/z", "", "https://a b.c"]) {
    await expect(
      t.mutation(api.feed.post, {
        ...as(author),
        dayKey: "2026-12-10",
        caption: "x",
        link: { url },
      } as any)
    ).rejects.toThrow(/BAD_LINK/);
  }
});

test("nothing at all is still an empty moment", async () => {
  const t = convexTest(schema);
  const author = await signUp(t, "author");
  await expect(
    t.mutation(api.feed.post, { ...as(author), dayKey: "2026-12-10" } as any)
  ).rejects.toThrow(/EMPTY_MOMENT/);
});
