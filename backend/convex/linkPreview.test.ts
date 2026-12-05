import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { api } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import schema from "./schema";

/** Sender-built link previews: the image rides as the strong `posterStorageId`. */

type T = ReturnType<typeof convexTest>;
beforeEach(() => {
  vi.useFakeTimers();
});
afterEach(() => {
  vi.useRealTimers();
});

async function signUp(t: T, username: string) {
  const u = await t.mutation(api.auth.signup, {
    username,
    name: username,
    passwordHash: `hash-${username}`,
    recoveryKeyHash: `recovery-${username}`,
    deviceId: `device-${username}`,
  });
  return u;
}
const as = (w: any) => ({ sessionToken: w.token, userId: w.userId as any });
const store = (t: T) =>
  t.run((ctx: any) => ctx.storage.store(new Blob([new Uint8Array(64)], { type: "image/jpeg" })));
const alive = (t: T, id: any) => t.run(async (ctx: any) => (await ctx.db.system.get(id)) !== null);
const row = (t: T, id: any) => t.run((ctx: any) => ctx.db.get(id)) as Promise<any>;

async function setup() {
  const t = convexTest(schema);
  const me = await signUp(t, "me");
  const roomId = (await t.mutation(api.rooms.create, {
    ...as(me),
    name: "room",
    isPrivate: false,
  } as any)) as Id<"rooms">;
  return { t, me, roomId };
}
const URL_ = "https://example.com/a";

describe("sender-built link preview", () => {
  test("stored with caps, image is a ref'd poster, text row is not a gallery item", async () => {
    const { t, me, roomId } = await setup();
    const poster = await store(t);
    const id = (await t.mutation(api.messages.send, {
      ...as(me),
      roomId,
      content: `look ${URL_}`,
      posterStorageId: poster,
      linkPreview: { url: URL_, title: "T".repeat(900), description: "D".repeat(900), siteName: "S".repeat(500) },
    } as any)) as Id<"messages">;
    const m = await row(t, id);
    expect(m.linkPreview.title).toHaveLength(300);
    expect(m.linkPreview.description).toHaveLength(500);
    expect(m.linkPreview.siteName).toHaveLength(100);
    expect(m.posterStorageId).toBe(poster);
    expect(m.galleryBucket).toBeUndefined();
    expect(m.hasLink).toBe(true);
  });

  test("a preview for a url the text lacks is dropped with its image", async () => {
    const { t, me, roomId } = await setup();
    const poster = await store(t);
    const id = (await t.mutation(api.messages.send, {
      ...as(me),
      roomId,
      content: "no link here",
      posterStorageId: poster,
      linkPreview: { url: URL_, title: "x" },
    } as any)) as Id<"messages">;
    const m = await row(t, id);
    expect(m.linkPreview).toBeUndefined();
    expect(m.posterStorageId).toBeUndefined();
    expect(await alive(t, poster)).toBe(false);
  });

  test("an edit that removes the link drops the preview and frees the image", async () => {
    const { t, me, roomId } = await setup();
    const poster = await store(t);
    const id = (await t.mutation(api.messages.send, {
      ...as(me),
      roomId,
      content: `see ${URL_}`,
      posterStorageId: poster,
      linkPreview: { url: URL_ },
    } as any)) as Id<"messages">;
    // Editing words around the url keeps it.
    await t.mutation(api.messages.editMessage, { ...as(me), messageId: id, content: `hey ${URL_}` } as any);
    expect((await row(t, id)).linkPreview).toBeDefined();
    expect(await alive(t, poster)).toBe(true);
    await t.mutation(api.messages.editMessage, { ...as(me), messageId: id, content: "gone" } as any);
    const m = await row(t, id);
    expect(m.linkPreview).toBeUndefined();
    expect(m.posterStorageId).toBeUndefined();
    expect(await alive(t, poster)).toBe(false);
  });
});
