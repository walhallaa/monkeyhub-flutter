import { v } from "convex/values";
import type { Doc, Id } from "./_generated/dataModel";
import { internal } from "./_generated/api";
import { alertBurstStep } from "./alertBurst";
import { E2EE_ERR } from "./e2ee";
import { E2EE_ROOM_PREVIEW } from "./e2eeRead";
import { internalQuery } from "./_generated/server";
import { mutation, query } from "./functions";
import { noteEngaged } from "./engagement";
import { attachFile, claimUpload } from "./files";
import { getLiveRoom } from "./deletionCore";
import {
  EDIT_WINDOW_MS,
  ERR_E2EE_PLAINTEXT,
  MAX_EDITS_PER_MINUTE,
  galleryBucketFor,
  guardOutgoing,
  permissionsFor,
  throttleSend,
} from "./messages";
import { recordMentions } from "./mentions";
import { b64 } from "./pushSeal";
import { consume } from "./rateLimit";
import { assertRoomAllows } from "./roomPolicy";
import { callerSessionId } from "./sessionCore";
import { vanishUntilFor } from "./vanishCore";
import { canSeeMessage } from "./whisperCore";

/**
 * The encrypted send path (docs/design/e2ee.html 8.5, 9; phase 1).
 *
 * A SEPARATE mutation from `messages.send`, not new optional args on it: its
 * validator has no plaintext field at all (no `content`, `formatting`,
 * `linkPreview`, `fileName`, coordinates, GIF urls), so "stores no plaintext" is
 * structural rather than a rule somebody must remember, and `messages.send`
 * keeps its exact args and behaviour for every build in the stores.
 *
 * What stays plaintext on the row is what the server needs (design 6.2): `type`
 * (a hint: text, image, ...), blob ids (quotas, reaper, `fileRefs`), `fileSize`,
 * `replyToId`/`rootId`, `mentions[].userId`, `albumId`, `clientId`, client
 * declared `hasLink`, official-pack `stickerId`. Everything else rides inside
 * `ct`: text, formatting, reply snippet, media key and dimensions, file name,
 * link preview, location, GIF url.
 *
 * Gate (8.5): the sender's CURRENT session must be an install with a live
 * `e2eeDevices` row and a live leaf in the room's active group; the message
 * must name that group and its current epoch; and the group must have no
 * pending removals. A stale epoch or pending removal fails with the existing
 * `E2EE_EPOCH_STALE` / `E2EE_REMOVALS_PENDING`; the client commits
 * (`e2ee.pendingLeaves`, `e2ee.commit`), re-encrypts and retries.
 *
 * Cost per send (R17), against the handbook budget of 12 reads / 4 writes:
 *  reads  ~12: membership + sender + room (1 round), throttle row, session +
 *         e2ee device + group + leaf (4), DM block pair (2, DMs), parent
 *         (reply only), roster rows (mentions only), upload ledgers (media only).
 *         No filter roster scan, no mention username lookups.
 *  writes ~4: message row (+ its seq/room-counts hook), room card patch,
 *         throttle row, `sendBuckets`; +1 per attached blob.
 *  re-runs per recipient: the same as a plaintext send (room patch, message
 *         subscription). Idle cost: 0.
 */

/** Largest `ct` the row stores. Rows are re-sent 100 at a time by `list`. */
export const MAX_CT_BYTES = 32 * 1024;
/** A `frank` is a 32-byte franking tag (design 15). */
const FRANK_BYTES = 32;
/** The biggest `ct` the sealed push carries; larger ones are fetched by the extension. */
export const PUSH_CT_MAX_BYTES = 1800;
const MAX_MENTIONS = 20;
const MAX_CLIENT_ID = 64;
const MAX_ALBUM_ID = 64;

export const E2EE_SEND_ERR = {
  notEnabled: "E2EE_NOT_ENABLED",
  removalsPending: "E2EE_REMOVALS_PENDING",
  unsupported: "E2EE_UNSUPPORTED",
} as const;

/**
 * Content kinds an encrypted row may declare. Phase 1 scope: text, media,
 * voice, files, video notes, static location, GIFs, official stickers.
 * Not here (later phases, they stay plaintext "not encrypted" rows through
 * `messages.send`): polls, checklists, events, live location, view-once.
 */
const ENCRYPTED_TYPES: ReadonlySet<string> = new Set([
  "text",
  "url",
  "image",
  "video",
  "videoNote",
  "audio",
  "file",
  "location",
  "gif",
  "sticker",
]);

/**
 * The sender's group gate. Throws unless this call may add an application
 * message to [room]'s active group at [mlsGroupId]/[epoch]. Returns the group.
 */
async function assertMayWrite(
  ctx: any,
  room: Doc<"rooms">,
  userId: Id<"users">,
  mlsGroupId: Id<"mlsGroups">,
  epoch: number,
): Promise<Doc<"mlsGroups">> {
  if (room.e2ee !== 1) throw new Error(E2EE_SEND_ERR.notEnabled);
  const group = await ctx.db
    .query("mlsGroups")
    .withIndex("by_room_status", (q: any) => q.eq("roomId", room._id).eq("status", "active"))
    .first();
  if (!group || group._id !== mlsGroupId) throw new Error(E2EE_ERR.notFound);
  if (group.epoch !== epoch) throw new Error(E2EE_ERR.epochStale);
  if (group.pendingRemovals > 0) throw new Error(E2EE_SEND_ERR.removalsPending);

  // The install this call came in on: a live e2ee device with a live leaf.
  const sessionId = callerSessionId(ctx);
  const session = sessionId ? await ctx.db.get(sessionId) : null;
  if (!session || session.userId !== userId) throw new Error(E2EE_ERR.forbidden);
  const devices = await ctx.db
    .query("e2eeDevices")
    .withIndex("by_user_device", (q: any) => q.eq("userId", userId).eq("deviceId", session.deviceId))
    .take(10);
  const device = devices.find((d: any) => d.revokedAt === undefined);
  if (!device) throw new Error(E2EE_ERR.forbidden);
  const leaves = await ctx.db
    .query("mlsLeaves")
    .withIndex("by_user", (q: any) => q.eq("userId", userId).eq("groupId", group._id))
    .take(100);
  if (!leaves.some((l: any) => l.deviceKeyId === device._id && !l.removalPending)) {
    throw new Error(E2EE_ERR.forbidden);
  }
  return group;
}

function capCt(ct: ArrayBuffer) {
  if (ct.byteLength === 0 || ct.byteLength > MAX_CT_BYTES) throw new Error(E2EE_ERR.tooBig);
}

export const sendEncrypted = mutation({
  args: {
    roomId: v.id("rooms"),
    /** An MLS PrivateMessage with the padded payload (design 6.2). */
    ct: v.bytes(),
    mlsGroupId: v.id("mlsGroups"),
    epoch: v.number(),
    /** A content-kind hint the server needs for tabs and gating; default "text". */
    type: v.optional(v.string()),
    /** Idempotency key, as `messages.send`. */
    clientId: v.optional(v.string()),
    frank: v.optional(v.bytes()),
    replyToId: v.optional(v.id("messages")),
    /** Who the sender meant; the server keeps the roster members and their ids only. */
    mentionedUserIds: v.optional(v.array(v.id("users"))),
    /** Encrypted blobs: the same claim, attach and release path as plaintext media. */
    mediaStorageId: v.optional(v.id("_storage")),
    posterStorageId: v.optional(v.id("_storage")),
    /** Padme-bucketed size; the quota reads `uploads.size`. */
    fileSize: v.optional(v.number()),
    /** Declared by the sender (the server cannot look): tags the LINKS tab. */
    hasLink: v.optional(v.boolean()),
    albumId: v.optional(v.string()),
    /** An official pack sticker is a public reference, so it stays plaintext. */
    stickerId: v.optional(v.id("stickers")),
  },
  handler: async (ctx, a) => {
    const { roomId, userId, ct, mlsGroupId, epoch, clientId } = a;
    const type = a.type ?? "text";
    if (!ENCRYPTED_TYPES.has(type)) throw new Error(E2EE_SEND_ERR.unsupported);
    capCt(ct);
    if (a.frank && a.frank.byteLength !== FRANK_BYTES) throw new Error(E2EE_ERR.badRequest);
    if (clientId !== undefined && (clientId.length === 0 || clientId.length > MAX_CLIENT_ID)) {
      throw new Error(E2EE_ERR.badRequest);
    }

    // A retry of a send that landed is answered with the original row before
    // the rate limit and the upload claim, exactly as `messages.send` does.
    if (clientId !== undefined) {
      const existing = await ctx.db
        .query("messages")
        .withIndex("by_room_user_client", (q) =>
          q.eq("roomId", roomId).eq("userId", userId).eq("clientId", clientId),
        )
        .first();
      if (existing) return existing._id;
    }
    await throttleSend(ctx, userId, 1);

    const hasBlob = a.mediaStorageId !== undefined;
    // `guardOutgoing` is the shared authority on who may write where: membership,
    // posting policy, child guard, DM blocks. Nothing is reimplemented here.
    const { room, roster, expiresAt, resolvedSenderName } = await guardOutgoing(
      ctx,
      roomId,
      userId,
      { ...permissionsFor(type, hasBlob), actions: a.replyToId ? ["reply"] : [] },
    );
    if (!room) throw new Error(E2EE_ERR.notFound);
    const group = await assertMayWrite(ctx, room, userId, mlsGroupId, epoch);
    const sentAt = Date.now();
    // Timed deletion of ciphertext is phase 2.
    if (expiresAt !== undefined || vanishUntilFor(room, sentAt) !== undefined) {
      throw new Error(E2EE_SEND_ERR.unsupported);
    }

    await claimUpload(ctx, a.mediaStorageId, userId, "media", { solo: (room.memberCount ?? 0) <= 1 });
    await claimUpload(ctx, a.posterStorageId, userId, "media", { solo: (room.memberCount ?? 0) <= 1 });
    await noteEngaged(ctx, userId);

    // Sticker: an official pack's public ref only.
    let stickerFields: Record<string, any> = {};
    if (type === "sticker") {
      const sticker = a.stickerId ? await ctx.db.get(a.stickerId) : null;
      const pack = sticker && sticker.deletedAt === undefined ? await ctx.db.get(sticker.packId) : null;
      if (!sticker || !pack || pack.kind !== "official") throw new Error(E2EE_ERR.badRequest);
      stickerFields = {
        stickerId: sticker._id,
        stickerStorageId: sticker.storageId,
        stickerFormat: sticker.format,
      };
    }

    // Reply: a parent in the SAME room, else both ids are dropped (never a
    // dangling id). The quote text lives inside `ct`; the snapshot row keeps
    // only who and what kind, which is enough for the "__DELETED__" marker.
    let reply: Record<string, any> = {};
    if (a.replyToId) {
      const parent = await ctx.db.get(a.replyToId);
      if (parent && parent.roomId === roomId) {
        reply = {
          replyToId: a.replyToId,
          rootId: parent.rootId ?? parent._id,
          replyToPreview: { senderId: parent.userId, contentPreview: "", type: parent.type ?? "text" },
        };
      }
    }

    // Mentions: ids of roster members only; names are not stored (they sit in `ct`).
    let mentions: { userId: Id<"users">; username: string }[] | undefined;
    if (a.mentionedUserIds && a.mentionedUserIds.length > 0) {
      const wanted = [...new Set(a.mentionedUserIds.slice(0, MAX_MENTIONS).map(String))].filter(
        (id) => id !== userId.toString(),
      );
      if (wanted.length > 0) {
        const members = new Set((await roster()).map((m: any) => m.userId.toString()));
        const kept = wanted.filter((id) => members.has(id));
        if (kept.length > 0) mentions = kept.map((id) => ({ userId: id as Id<"users">, username: "" }));
      }
    }

    const messageId = await ctx.db.insert("messages", {
      roomId,
      userId,
      content: "",
      createdAt: sentAt,
      type,
      e2ee: 1,
      ct,
      mlsGroupId: group._id,
      epoch,
      ...(a.frank ? { frank: a.frank } : {}),
      ...(a.mediaStorageId ? { mediaStorageId: a.mediaStorageId } : {}),
      ...(a.posterStorageId ? { posterStorageId: a.posterStorageId } : {}),
      ...(a.fileSize !== undefined && Number.isFinite(a.fileSize) && a.fileSize >= 0 ? { fileSize: a.fileSize } : {}),
      galleryBucket: galleryBucketFor(type, hasBlob, false),
      ...(a.hasLink === true ? { hasLink: true } : {}),
      ...(clientId !== undefined ? { clientId } : {}),
      ...(a.albumId && a.albumId.length <= MAX_ALBUM_ID ? { albumId: a.albumId } : {}),
      ...stickerFields,
      ...reply,
      ...(mentions ? { mentions } : {}),
    });
    if (a.mediaStorageId) {
      await attachFile(ctx, a.mediaStorageId, { table: "messages", id: messageId.toString(), field: "mediaStorageId" });
    }
    if (a.posterStorageId) {
      await attachFile(ctx, a.posterStorageId, { table: "messages", id: messageId.toString(), field: "posterStorageId" });
    }

    // The room card carries no text; the same patch also moves the burst clock.
    const prevMessageTime: number | undefined = room.lastMessageTime;
    const burst = alertBurstStep(prevMessageTime, room.alertBurstAt, sentAt);
    await ctx.db.patch(roomId, {
      lastMessage: E2EE_ROOM_PREVIEW,
      lastMessageTime: sentAt,
      lastMessageSenderId: userId,
      ...(burst.burstAt !== room.alertBurstAt ? { alertBurstAt: burst.burstAt } : {}),
    });
    if (mentions) {
      await recordMentions(ctx, {
        roomId,
        messageId,
        createdAt: sentAt,
        userIds: mentions.map((m) => m.userId),
      });
    }

    await ctx.scheduler.runAfter(0, internal.notifications.sendMessagePush, {
      roomId,
      messageId,
      senderId: userId,
      // The account's own name, as `guardOutgoing` resolves it: never the caller's.
      senderName: resolvedSenderName,
      content: E2EE_ROOM_PREVIEW,
      type,
      mentionedUserIds: mentions?.map((m) => m.userId),
      e2ee: {
        mlsGroupId: group._id,
        epoch,
        ...(ct.byteLength <= PUSH_CT_MAX_BYTES ? { ct: b64(new Uint8Array(ct)) } : {}),
      },
      ...(!burst.alerts && prevMessageTime !== undefined ? { burstSince: prevMessageTime } : {}),
    });
    return messageId;
  },
});

/**
 * Edit an encrypted text message: a new `ct` on the same row (the client keeps
 * an edit counter inside it, design 9), under the same gate as a send. Sender
 * only, text kinds only, inside the same window as `messages.editMessage`. No
 * push, no room-card change (the card is a constant). Returns "OK" or
 * "EDIT_WINDOW_EXPIRED", like `editMessage`.
 */
export const editEncrypted = mutation({
  args: {
    messageId: v.id("messages"),
    ct: v.bytes(),
    mlsGroupId: v.id("mlsGroups"),
    epoch: v.number(),
  },
  returns: v.string(),
  handler: async (ctx, { messageId, userId, ct, mlsGroupId, epoch }) => {
    await consume(ctx, `edit:${userId}`, MAX_EDITS_PER_MINUTE, 60 * 1000);
    capCt(ct);
    const msg = await ctx.db.get(messageId);
    if (!msg) throw new Error("MESSAGE_NOT_FOUND");
    if (msg.userId !== userId) throw new Error("NOT_AUTHORIZED");
    if (msg.e2ee !== 1) throw new Error(ERR_E2EE_PLAINTEXT);
    const type = msg.type ?? "text";
    if (type !== "text" && type !== "url") throw new Error("NOT_AUTHORIZED");
    if (Date.now() - msg.createdAt > EDIT_WINDOW_MS) return "EDIT_WINDOW_EXPIRED";
    const room = await getLiveRoom(ctx, msg.roomId);
    if (!room) throw new Error("ROOM_NOT_FOUND");
    await assertRoomAllows(ctx, room, userId, { kinds: ["text"] });
    const group = await assertMayWrite(ctx, room, userId, mlsGroupId, epoch);
    await ctx.db.patch(messageId, {
      ct,
      mlsGroupId: group._id,
      epoch,
      edited: true,
      editedAt: Date.now(),
    });
    return "OK";
  },
});


/**
 * One ciphertext row for a device that got `fetch: "1"` in a push or is
 * catching up (docs/design/e2ee.html 10.2). Shared by the authenticated query
 * and the proof-checked HTTP route. Null for anything the caller may not read
 * (no row, a plaintext row, not a member), so a probe learns nothing.
 *
 * Cost: 3 reads (message, membership, none else), 0 writes, idle 0.
 */
async function ciphertextFor(ctx: any, messageId: Id<"messages">, userId: Id<"users">) {
  const m = await ctx.db.get(messageId);
  if (!m || m.e2ee !== 1 || !m.ct || !m.mlsGroupId || m.epoch === undefined) return null;
  // Not reachable in v1 (whispers are refused in encrypted rooms), gated anyway.
  if (!canSeeMessage(userId, m, ctx)) return null;
  const member = await ctx.db
    .query("roomMembers")
    .withIndex("by_room_user", (q: any) => q.eq("roomId", m.roomId).eq("userId", userId))
    .first();
  if (!member) return null;
  return {
    ct: m.ct as ArrayBuffer,
    mlsGroupId: m.mlsGroupId as Id<"mlsGroups">,
    epoch: m.epoch as number,
    senderId: m.userId as Id<"users">,
    roomId: m.roomId as Id<"rooms">,
  };
}

/** Authenticated path (the Dart push handler has a session). */
export const fetchCiphertext = query({
  args: { messageId: v.id("messages") },
  handler: async (ctx, { userId, messageId }) => ciphertextFor(ctx, messageId, userId),
});

/** Proof path (`/e2ee/fetch`, http.ts): the extension has no session. */
export const fetchCiphertextInternal = internalQuery({
  args: { messageId: v.id("messages"), userId: v.id("users") },
  handler: async (ctx, { messageId, userId }) => {
    const r = await ciphertextFor(ctx, messageId, userId);
    return r ? { ...r, ct: b64(new Uint8Array(r.ct)) } : null;
  },
});
