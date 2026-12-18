import { internalQuery } from "./_generated/server";
import { callerDrawsWhispers } from "./sessionCore";
import { mutation, query } from "./functions";
import { internal } from "./_generated/api";
import { v } from "convex/values";
import {
  ERR_APPROVAL_REQUIRED,
  assertChildMayReach,
  assertChildPolicy,
  childMayUseRoom,
  isChild,
} from "./childGuard";
import { assertNoSystemAccount, assertNotSystemRoom } from "./systemAccount";
import { assertCleanName, assertCleanText } from "./contentFilter";
import { lensFor, levelOf, seenVisibilityOf } from "./visibility";
import { roomUnread } from "./unread";
import { muteRoster, muteRosterFor, stateOf } from "./roomState";
import { MUTE_ALWAYS, resolveMute } from "./mute";
import { attachFile, claimUpload, releaseFile } from "./files";
import { wipeRoomCompletely } from "./roomCleanup";
import { getLiveUser, isTombstoned } from "./deletionCore";
import { assertSeenTimer, isSecretRoom, syncSecretClock } from "./vanishCore";
import {
  ROLE_MEMBER,
  ROLE_OWNER,
  addMembership,
  clearReleasedAvatarRequests,
  assertAdmin,
  assertOwner,
  isGroupRoom,
  membershipOf,
  removeMembership,
  assertNotRemoved,
} from "./roomAdmin";
import { grantRoomAccess } from "./roomAccess";
import { whispersAllowedFor } from "./whisperCore";
import { personFor } from "./profileView";
import {
  assertNotLocked,
  clearFailures,
  noteFailure,
  refusal,
  roomPasswordKey,
  consume,
} from "./rateLimit";
import { LIMITED_ROOMS_CREATED_PER_DAY, assertSocialLinked, capFor, trustOf } from "./trust";

/** Rooms one account may create per day. */
const MAX_ROOMS_CREATED_PER_DAY = 10;
/** Public rooms Discover lists, most recently active first. */
const DISCOVER_LIMIT = 200;
const ROOM_NAME_MAX = 100;
const ROOM_DESCRIPTION_MAX = 500;

function assertRoomTextLengths(name: string, description: string | undefined) {
  if (name.length > ROOM_NAME_MAX) throw new Error("ROOM_NAME_TOO_LONG");
  if ((description ?? "").length > ROOM_DESCRIPTION_MAX) {
    throw new Error("ROOM_DESCRIPTION_TOO_LONG");
  }
}

/**
 * Names under `dm:` are the system's own keys (`dm:self:<id>` is a user's
 * Saved Messages, `dm:regular:<a>:<b>` a direct chat), looked up by name.
 * A user-chosen room must never take one: a room created as
 * `dm:self:<someoneElse>` before that person first opened Saved Messages
 * would be found as theirs. Refused wherever a user writes a room name.
 */
export const ERR_ROOM_NAME_RESERVED = "ROOM_NAME_RESERVED";

export function assertUserRoomName(name: string): void {
  if (name.trim().toLowerCase().startsWith("dm:")) throw new Error(ERR_ROOM_NAME_RESERVED);
}

export const create = mutation({
  args: {
    name: v.string(),
    description: v.optional(v.string()),
    isPrivate: v.boolean(),
    userId: v.id("users"),
    passwordHash: v.optional(v.string()),
    type: v.optional(v.string()),           // "regular" | "secret"
    messageLifetime: v.optional(v.number()), // seconds
    // Secret rooms: whether the lifetime counts from "sent" (default) or from
    // everyone having "seen" the message. Ignored for regular rooms.
    messageClock: v.optional(v.union(v.literal("seen"), v.literal("sent"))),
  },
  handler: async (ctx, { name, description, isPrivate, userId, passwordHash, type, messageLifetime, messageClock }) => {
    // Children can't make rooms unless a guardian switched it on, and even
    // then only private ones — a child publishing a public room would be a
    // discoverable surface nobody approved.
    await assertChildPolicy(ctx, userId, "canCreateRooms");
    // A public room is listed in Discover for everyone: Apple or Google first.
    // Private rooms stay open to every account, on a smaller daily allowance
    // while unlinked or new (see trust.ts).
    const trust = await trustOf(ctx, userId);
    if (!isPrivate) assertSocialLinked(trust);
    await consume(ctx, `roomcreate:${userId}`, capFor(trust, MAX_ROOMS_CREATED_PER_DAY, LIMITED_ROOMS_CREATED_PER_DAY), 24 * 60 * 60 * 1000);
    assertRoomTextLengths(name, description);
    assertUserRoomName(name);
    const creatorIsChild = await isChild(ctx, userId);
    const visibility = creatorIsChild ? true : isPrivate;
    // A room's name and description are shown to everyone who can find it.
    assertCleanName(name);
    assertCleanText(description);

    const existing = await ctx.db
      .query("rooms")
      .withIndex("by_name", (q) => q.eq("name", name))
      .first();
    if (existing) throw new Error("ROOM_EXISTS");

    const clock = type === "secret" ? messageClock : undefined;
    if (clock === "seen") assertSeenTimer(messageLifetime);
    const roomId = await ctx.db.insert("rooms", {
      name,
      description,
      createdBy: userId,
      createdAt: Date.now(),
      isPrivate: visibility,
      // Counted up by `addMembership`, which is what enforces the per-user
      // room cap on creation too; a throw there rolls the room back.
      memberCount: 0,
      passwordHash: passwordHash && passwordHash.length > 0 ? passwordHash : undefined,
      type: type ?? "regular",
      messageLifetime,
      ...(clock !== undefined ? { messageClock: clock } : {}),
    });
    await addMembership(ctx, roomId, userId, ROLE_OWNER);
    if (clock === "seen") {
      await syncSecretClock(ctx, await ctx.db.get(roomId), Date.now());
    }
    return roomId;
  },
});

export const join = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    passwordHash: v.optional(v.string()),
  },
  handler: async (ctx, { roomId, userId, passwordHash }) => {
    const room = await ctx.db.get(roomId);
    if (!room || isTombstoned(room)) throw new Error("ROOM_NOT_FOUND");

    // This is the DISCOVER door, and Discover lists public rooms only. A
    // private room is reachable here solely by knowing its id, and room ids
    // travel further than people assume — they ride along in forwarded
    // content, in shared-media payloads, in anything a member ever copied.
    // Every legitimate way into a private room now goes through a token
    // somebody chose to hand out (`roomInvites.redeem`) or a person who was
    // named (`roomInvitations.respond`), so the id alone stops being a key.
    //
    // Existing rooms are unaffected: nothing in the client has ever called
    // this with a private room, because nothing shows the user one to call it
    // with.
    if (room.isPrivate) throw new Error("ROOM_IS_PRIVATE");
    await assertNotRemoved(ctx, roomId, userId);
    // Discover puts strangers in one room: Apple or Google first (trust.ts).
    // Invite links and named invitations do not come through here, so an
    // unlinked account can still be brought in by someone who chose to.
    assertSocialLinked(await trustOf(ctx, userId));

    if (room.passwordHash) {
      if (!passwordHash || passwordHash.length === 0) throw new Error("ROOM_PASSWORD_REQUIRED");
      const key = roomPasswordKey(roomId, userId);
      await assertNotLocked(ctx, key);
      if (passwordHash !== room.passwordHash) {
        await noteFailure(ctx, key);
        return refusal("ROOM_PASSWORD_INVALID");
      }
      await clearFailures(ctx, key);
    }

    // Children need a guardian's yes first. `childMayUseRoom` already lets a
    // family-only room through, so a parent adding their kid to the family
    // group chat doesn't need an approval round-trip. The client turns this
    // error into the "ask a grown-up" sheet rather than a failure.
    if (await isChild(ctx, userId)) {
      if (!(await childMayUseRoom(ctx, userId, roomId))) {
        throw new Error(ERR_APPROVAL_REQUIRED);
      }
    }

    // Idempotent, and the single place `memberCount` and the `seenVisibility`
    // stamp are kept honest — shared with the invite and link paths so the
    // three cannot drift. See `roomAdmin.addMembership`.
    await addMembership(ctx, roomId, userId, ROLE_MEMBER);
  },
});

export const leave = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users") },
  handler: async (ctx, { roomId, userId }) => {
    // Leaving a system room is the worst of the three refusals below, because
    // it half-works: the membership row goes, the room lives on, and the next
    // report arrives somewhere the maintainer can no longer see.
    await assertNotSystemRoom(ctx, roomId);

    // The teardown itself lives in `roomAdmin.removeMembership`, shared with
    // being removed by an admin. Walking out and being shown the door leave
    // exactly the same debris — the departing member's bookmarks (which go,
    // pointedly unlike their pins), their outstanding invite and join-request
    // rows, the room's member count, the empty-room wipe, and the deferred
    // view-once recount — and that sweep is easy to get subtly wrong twice.
    //
    // It also re-seats the owner if the person leaving held that seat, which
    // this mutation never used to do: before the admin tier, an owner walking
    // out left a room nobody could rename, retitle or delete ever again.
    await removeMembership(ctx, roomId, userId);
  },
});

export const deleteRoom = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users") },
  handler: async (ctx, { roomId, userId }) => {
    const room = await ctx.db.get(roomId);
    if (!room) throw new Error("ROOM_NOT_FOUND");
    // Already on its way out (a double tap, or the other side of a DM): the
    // teardown is queued, so a second delete has nothing left to do.
    if (isTombstoned(room)) return;
    // Before the DM branch below, which would otherwise wave this through:
    // the report room IS a DM, so "either side may end it" would apply to it.
    await assertNotSystemRoom(ctx, roomId);

    // A DM has no real "owner" — createdBy is just whichever of the two
    // people happened to open it first. Gating deletion on that would leave
    // the other participant unable to ever end the conversation, so either
    // side of a DM may delete it. Group rooms keep the owner-only rule.
    //
    // For groups that rule is now the membership ROLE, not `createdBy`. The
    // difference is load-bearing: ownership can be transferred, and an owner
    // who deletes their account hands the room to an heir. Both left the old
    // `createdBy` test pointing at somebody who could no longer act — or, after
    // `auth.purgeUser`, at a row nobody could reach at all.
    if (!isGroupRoom(room)) {
      if (!(await membershipOf(ctx, roomId, userId))) {
        throw new Error("NOT_AUTHORIZED");
      }
    } else {
      await assertOwner(ctx, roomId, userId);
    }

    await wipeRoomCompletely(ctx, roomId);
  },
});

export const updatePassword = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    passwordHash: v.optional(v.string()),
  },
  handler: async (ctx, { roomId, userId, passwordHash }) => {
    const room = await ctx.db.get(roomId);
    if (!room || isTombstoned(room)) throw new Error("ROOM_NOT_FOUND");
    // Any admin, not just the creator. A room password is a door key like the
    // invite link is, and the people trusted to rotate one are the people
    // trusted to rotate the other.
    await assertAdmin(ctx, roomId, userId);
    await ctx.db.patch(roomId, {
      passwordHash: passwordHash && passwordHash.length > 0 ? passwordHash : undefined,
    });
  },
});

export const updateRoom = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    name: v.string(),
    description: v.optional(v.string()),
    isPrivate: v.optional(v.boolean()),
    messageLifetime: v.optional(v.number()),
    // Secret rooms only. Once secret, always secret: only the timer (and the
    // clock it counts on) can change, never back to a regular room.
    messageClock: v.optional(v.union(v.literal("seen"), v.literal("sent"))),
  },
  handler: async (ctx, { roomId, userId, name, description, isPrivate, messageLifetime, messageClock }) => {
    const room = await ctx.db.get(roomId);
    if (!room || isTombstoned(room)) throw new Error("ROOM_NOT_FOUND");
    // A system room's name is load-bearing (`ensureReportRoom` looks it up by
    // the exact `dm:regular:<a>:<b>` string), and it has no description or
    // visibility a user should be setting. The client hides the fields; this
    // makes it a rule.
    await assertNotSystemRoom(ctx, roomId);
    // Group settings are an ADMIN act now. This used to be "any member can
    // update", which in a group of any size meant the name, description,
    // visibility and disappearing-message timer were editable by whoever felt
    // like it — including someone who joined a minute ago off a link.
    //
    // A DM keeps the any-participant rule: it has no admins to ask, and the
    // client only ever sends the message-lifetime field for one.
    if (isGroupRoom(room)) {
      await assertAdmin(ctx, roomId, userId);
    } else if (!(await membershipOf(ctx, roomId, userId))) {
      throw new Error("NOT_AUTHORIZED");
    }

    const trimmed = name.trim();
    if (trimmed !== room.name) assertUserRoomName(trimmed);
    if (!trimmed) throw new Error("ROOM_NAME_REQUIRED");
    assertRoomTextLengths(trimmed, description);
    assertCleanName(trimmed);
    assertCleanText(description);
    if (trimmed !== room.name) {
      const existing = await ctx.db
        .query("rooms")
        .withIndex("by_name", (q) => q.eq("name", trimmed))
        .first();
      if (existing && existing._id.toString() !== roomId.toString()) {
        throw new Error("ROOM_EXISTS");
      }
    }

    const secret = isSecretRoom(room);
    const nextClock = secret && messageClock !== undefined ? messageClock : room.messageClock;
    const nextLifetime = messageLifetime !== undefined ? messageLifetime : room.messageLifetime;
    if (secret && nextClock === "seen" && (messageClock !== undefined || messageLifetime !== undefined)) {
      assertSeenTimer(nextLifetime);
    }
    await ctx.db.patch(roomId, {
      name: trimmed,
      description: description && description.length > 0 ? description : undefined,
      ...(isPrivate !== undefined ? { isPrivate } : {}),
      ...(messageLifetime !== undefined ? { messageLifetime } : {}),
      ...(secret && messageClock !== undefined ? { messageClock } : {}),
    });
    if (secret && (messageClock !== undefined || messageLifetime !== undefined)) {
      await syncSecretClock(
        ctx,
        { ...room, messageLifetime: nextLifetime, messageClock: nextClock },
        Date.now(),
      );
    }
  },
});

export const updateRoomAvatar = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    storageId: v.id("_storage"),
  },
  handler: async (ctx, { roomId, userId, storageId }) => {
    const room = await ctx.db.get(roomId);
    if (!room || isTombstoned(room)) throw new Error("ROOM_NOT_FOUND");
    await claimUpload(ctx, storageId, userId, "avatar");
    // Same rule as `updateRoom`, for the same reason — the avatar is the most
    // visible thing about a group, and it is the one a griefer reaches for.
    if (isGroupRoom(room)) {
      await assertAdmin(ctx, roomId, userId);
    } else if (!(await membershipOf(ctx, roomId, userId))) {
      throw new Error("NOT_AUTHORIZED");
    }
    const previous = room.avatarStorageId;
    await ctx.db.patch(roomId, { avatarStorageId: storageId });
    const holder = { table: "rooms", id: roomId.toString(), field: "avatarStorageId" };
    await attachFile(ctx, storageId, holder);
    // Free the blob we just stopped pointing at, or it bills forever with
    // nothing referencing it. Skip when the id is unchanged — deleting that
    // file would leave the room with a broken avatar.
    if (previous && previous !== storageId) {
      await releaseFile(ctx, previous, holder);
      await clearReleasedAvatarRequests(ctx, roomId, previous);
    }
  },
});

export const listPublic = query({
  identityArg: "viewerUserId" as const,
  args: { viewerUserId: v.optional(v.id("users")) },
  handler: async (ctx, { viewerUserId }) => {
    // A child doesn't get a filtered Discover — they get no Discover at all.
    // Returning [] here is the enforcement point; the client also hides the tab.
    //
    // Deliberately NOT conditioned on `childPolicy.publicRoomsEnabled` any
    // more. That flag is fixed at false and no longer settable (see
    // childGuard.DEFAULT_CHILD_POLICY), but rows written before that change can
    // still carry `true`, so reading it here would leave exactly the accounts
    // this is meant to protect still browsing strangers' rooms. The account
    // type is the whole test.
    if (viewerUserId) {
      const viewer = await ctx.db.get(viewerUserId);
      if (viewer?.accountType === "child") return [];
    }
    // The most active public rooms, not all of them. Every message in any
    // public room patches its row and re-runs this for everyone with Discover
    // open, so an unbounded list let a few thousand junk rooms take Discover
    // down for everybody.
    const rooms = await ctx.db
      .query("rooms")
      .withIndex("by_visibility_activity", (q) => q.eq("isPrivate", false))
      .order("desc")
      .take(DISCOVER_LIMIT);

    // Which of these the viewer is already in. Read once over `by_user` and
    // held as a Set — a per-room `by_room_user` lookup would be one query per
    // tile for something a single index scan answers.
    //
    // Without this, Discover has no way to tell a room you're in from one you
    // aren't until `rooms:join` rejects it server-side, which is after the join
    // sheet (and, for a child, the approval gate) has already been shown.
    const joined = new Set<string>();
    if (viewerUserId) {
      const memberships = await ctx.db
        .query("roomMembers")
        .withIndex("by_user", (q) => q.eq("userId", viewerUserId))
        .collect();
      for (const m of memberships) joined.add(m.roomId.toString());
    }

    // Strip passwordHash for security — expose only a boolean indicator
    // `lastMessage` is a room's content, which is for its members.
    return rooms.map(({ passwordHash, lastMessage, ...rest }) => {
      const isMember = joined.has(rest._id.toString());
      return {
        ...rest,
        ...(isMember ? { lastMessage } : {}),
        hasPassword: !!passwordHash,
        isMember,
      };
    });
  },
});

/**
 * The fields of a room the chat list draws: exactly what `ChatRoom.fromJson`
 * reads, and nothing else. No `...rest` spread (a room doc grows fields the list
 * never draws), and no `passwordHash`.
 */
const LIST_ROOM_FIELDS = [
  "_id",
  "_creationTime",
  "name",
  "description",
  "createdBy",
  "createdAt",
  "isPrivate",
  "memberCount",
  "lastMessage",
  "lastMessageTime",
  "lastMessageSenderId",
  "type",
  "messageLifetime",
  "messageClock",
  "avatarStorageId",
  "system",
  "postingPolicy",
  "vanishMode",
  "vanishAfterSeen",
  // E2EE state (docs/design/e2ee.html 8.3): lets the chat list show the lock
  // and route sends without waiting for a row. Absent on plaintext rooms.
  "e2ee",
  "e2eeAt",
] as const;

function listCard(room: any): Record<string, any> {
  const out: Record<string, any> = {};
  for (const k of LIST_ROOM_FIELDS) if (room[k] !== undefined) out[k] = room[k];
  out.hasPassword = !!room.passwordHash;
  return out;
}

/** What a viewer's own organisation (pin, archive, mute) adds to a list entry. */
function viewerFields(m: any): Record<string, any> {
  return {
    isPinned: m.isPinned ?? false,
    pinnedAt: m.pinnedAt ?? null,
    isArchived: m.archived ?? false,
    archivedAt: m.archivedAt ?? null,
    // RAW, not resolved against the clock: see `lib/models/room_mute.dart`.
    muteNotifications: m.muteNotifications ?? false,
    muteBadges: m.muteBadges ?? false,
    mutedUntil: m.mutedUntil ?? null,
  };
}

/**
 * The chat list: one entry per room the viewer is in.
 *
 * Per run, per room: the viewer's `roomUserState` row, the room doc and (only
 * while something is unread) the room's gap rows. Unread is exact arithmetic on
 * sequence numbers (`unread.ts`), not a message scan, and a DM's other member
 * is on the state row, not found by scanning the roster. A delivery report
 * writes `roomReceipts`, which this never reads, so it does not re-run.
 *
 * `scope` ("active" | "archived") narrows to one half of the viewer's list;
 * absent means everything, which is what builds already in users' hands expect.
 *
 * No `lastDeliveredAt`: reading it would make the list re-run on every
 * delivery report.
 */
export const listUserRooms = query({
  args: {
    userId: v.id("users"),
    scope: v.optional(v.union(v.literal("active"), v.literal("archived"))),
  },
  handler: async (ctx, { userId, scope }) => {
    const wantArchived = scope === undefined ? undefined : scope === "archived";
    const states = await ctx.db
      .query("roomUserState")
      .withIndex("by_user_archived", (q) =>
        wantArchived !== undefined
          ? q.eq("userId", userId).eq("archived", wantArchived)
          : q.eq("userId", userId),
      )
      .collect();

    const entries: any[] = [];
    const now = Date.now();
    await Promise.all(
      states.map(async (s) => {
        const room = await ctx.db.get(s.roomId);
        // A room being deleted vanishes from the list at once.
        if (!room || isTombstoned(room)) return;
        const unread = await roomUnread(ctx, room, s, now);
        let participantIds: string[] = [];
        if (room.name?.startsWith("dm:")) {
          if (room.name.startsWith("dm:self:")) participantIds = [userId.toString()];
          else if (s.dmPeerId) participantIds = [userId.toString(), s.dmPeerId.toString()];
          else {
            // A DM whose name the parser did not recognise: the old roster read.
            participantIds = (
              await ctx.db
                .query("roomMembers")
                .withIndex("by_room_user", (q) => q.eq("roomId", s.roomId))
                .collect()
            ).map((mem) => mem.userId.toString());
          }
        }
        // Whispers: the viewer's own newest whisper replaces the room's preview
        // when it is later, so their row shows it and moves by its time. Nobody
        // else's row changes (the room doc never holds a whisper).
        const wl = s.whisperLast;
        // Not on a device whose build cannot draw whispers: there they do not exist.
        const whisperNewer =
          wl !== undefined && wl.at > (room.lastMessageTime ?? 0) && callerDrawsWhispers(ctx);
        entries.push({
          ...listCard(room),
          ...(whisperNewer
            ? {
                lastMessage: wl.text,
                lastMessageTime: wl.at,
                lastMessageSenderId: wl.senderId,
                lastMessageWhisper: true,
              }
            : {}),
          whispersAllowed: whispersAllowedFor(room),
          participantIds,
          lastReadAt: s.readAt ?? null,
          unreadCount: unread.count,
          unreadCapped: unread.capped,
          hasMention: unread.hasMention,
          ...viewerFields(s),
        });
      }),
    );

    return entries.sort(
      (a, b) => (b.lastMessageTime ?? b.createdAt) - (a.lastMessageTime ?? a.createdAt),
    );
  },
});

/**
 * How many rooms the viewer has archived, for the "Archived (n)" row that sits
 * above a list fetched with `scope: "active"`. Reads only the state rows in the
 * archived half of the index. Not called by the app yet: it is the server half
 * of the archived-chats split (handbook C4), kept for that app change.
 */
/**
 * Group settings: whether members may whisper (messages only some members see).
 * Admin-only, like every other group-settings edit. Refused where whispers can
 * never exist (DMs, encrypted and system rooms) with WHISPER_NOT_ALLOWED.
 */
export const setWhispersAllowed = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users"), allowed: v.boolean() },
  returns: v.null(),
  handler: async (ctx, { roomId, userId, allowed }) => {
    const room = await ctx.db.get(roomId);
    if (!room || isTombstoned(room)) throw new Error("ROOM_NOT_FOUND");
    await assertNotSystemRoom(ctx, roomId);
    if (!isGroupRoom(room)) throw new Error("WHISPER_NOT_ALLOWED");
    await assertAdmin(ctx, roomId, userId);
    if (room.e2ee === 1) throw new Error("WHISPER_NOT_ALLOWED");
    const next = allowed ? "on" : "off";
    if (room.whispers !== next) await ctx.db.patch(roomId, { whispers: next });
    return null;
  },
});

export const archivedCount = query({
  args: { userId: v.id("users") },
  returns: v.number(),
  handler: async (ctx, { userId }) => {
    const archived = await ctx.db
      .query("roomUserState")
      .withIndex("by_user_archived", (q) => q.eq("userId", userId).eq("archived", true))
      .collect();
    return archived.length;
  },
});

/**
 * Per-viewer chat-list organization: pin/unpin and archive/unarchive a room
 * for the calling user only. Patches the caller's own `roomUserState` row, so
 * it never touches how the room looks to anyone else in it and never re-runs
 * a roster or read-state query. Not a member (no state row): silent no-op.
 */
async function patchOwnMembership(
  ctx: any,
  roomId: any,
  userId: any,
  patch: Record<string, unknown>
) {
  const state = await stateOf(ctx, roomId, userId);
  if (!state) return;
  const { isArchived, ...rest } = patch as any;
  await ctx.db.patch(state._id, {
    ...rest,
    ...("isArchived" in patch ? { archived: isArchived === true } : {}),
  });
}

export const pinRoom = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { roomId, userId }) => {
    await patchOwnMembership(ctx, roomId, userId, { isPinned: true, pinnedAt: Date.now() });
    return null;
  },
});

export const unpinRoom = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { roomId, userId }) => {
    await patchOwnMembership(ctx, roomId, userId, { isPinned: false, pinnedAt: undefined });
    return null;
  },
});

export const archiveRoom = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { roomId, userId }) => {
    await patchOwnMembership(ctx, roomId, userId, { isArchived: true, archivedAt: Date.now() });
    return null;
  },
});

export const unarchiveRoom = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { roomId, userId }) => {
    await patchOwnMembership(ctx, roomId, userId, { isArchived: false, archivedAt: undefined });
    return null;
  },
});

/**
 * Silence a room for the caller — either or both of its two noises, for a
 * bounded stretch or until they say otherwise. See `mute.ts`.
 *
 * [durationMs] is a LENGTH, not a deadline, and the deadline is computed here.
 * A client sending its own absolute instant would mute for the wrong length of
 * time on any device whose clock has drifted, and "muted until 8pm" would mean
 * 7:50 on a phone ten minutes fast. What lands in the row is still an absolute
 * epoch — the client needs one to say "until 8:00 PM" in the user's own
 * timezone — it is just this server's arithmetic rather than the caller's.
 * Omitting it means "always", stored as the `MUTE_ALWAYS` sentinel.
 *
 * A plain overwrite of all three columns, which is what makes re-muting an
 * already-muted room a non-case: there is no previous deadline to extend or
 * reconcile, only the one the user just picked.
 *
 * Deliberately permissive about WHICH rooms may be muted. Saved Messages
 * cannot usefully be muted — every push and every unread count already
 * excludes the sender, and you are the only sender there — but that is a fact
 * about the room's shape, and the client's capability table
 * (`lib/models/room_capabilities.dart`) is where this app decides what a kind
 * of room affords. Re-deriving that here in a second language would give the
 * two a chance to disagree, in exchange for stopping a mutation that provably
 * does nothing.
 */
export const muteRoom = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    notifications: v.boolean(),
    badges: v.boolean(),
    /** How long from now. Absent = always. */
    durationMs: v.optional(v.number()),
  },
  returns: v.null(),
  handler: async (ctx, { roomId, userId, notifications, badges, durationMs }) => {
    // Neither switch on is not a mute, it's an unmute — and letting it write a
    // live `mutedUntil` with nothing behind it would show a "Muted" pill on a
    // room that is anything but.
    if (!notifications && !badges) {
      await patchOwnMembership(ctx, roomId, userId, {
        muteNotifications: undefined,
        muteBadges: undefined,
        mutedUntil: undefined,
      });
      return null;
    }
    const until =
      durationMs === undefined || durationMs === null
        ? MUTE_ALWAYS
        // Clamped forward: a zero or negative duration would write a deadline
        // already in the past, i.e. a mute that was over before the mutation
        // returned, and the user would watch their own tap do nothing.
        : Date.now() + Math.max(1000, durationMs);
    await patchOwnMembership(ctx, roomId, userId, {
      muteNotifications: notifications,
      muteBadges: badges,
      mutedUntil: until,
    });
    return null;
  },
});

/**
 * End a mute early. Clears all three columns rather than winding `mutedUntil`
 * back, so an unmuted row is byte-identical to one that was never muted and
 * there is no half-state for a reader to misinterpret.
 */
export const unmuteRoom = mutation({
  args: { roomId: v.id("rooms"), userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { roomId, userId }) => {
    await patchOwnMembership(ctx, roomId, userId, {
      muteNotifications: undefined,
      muteBadges: undefined,
      mutedUntil: undefined,
    });
    return null;
  },
});

/**
 * The room's members, with each one's avatar and presence redacted to what
 * [viewerUserId] is allowed to see.
 *
 * This list is the app's single biggest source of other people's faces — it
 * backs the member sheet, room info, the chat header, and the avatar beside
 * every message bubble, because messages carry only a sender name and the
 * client resolves the face from here. It used to hand out `avatarStorageId`,
 * `status` and `lastSeen` raw, on the reasoning that everyone in the list is
 * already in a room with the viewer. Sharing a room is not consent: a public
 * room anyone can join made "avatar: nobody" mean nothing at all.
 *
 * `viewerUserId` is optional so builds already in users' hands keep working —
 * they just get the public-only view, which is the safe direction to fail.
 */
export const getMembers = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    viewerUserId: v.optional(v.id("users")),
  },
  handler: async (ctx, { roomId, viewerUserId }) => {
    const members = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId))
      .collect();
    // Members only; the roster is already read, so this costs nothing.
    if (!members.some((m) => m.userId === viewerUserId)) return [];
    const lens = await lensFor(ctx, viewerUserId);
    // B6 (handbook R2): name/photo from `profiles`, status from `presence`.
    // The relationship comes from the lens (friendships + guardianships), so a
    // users-row write (profile, presence mirror, anything) no longer re-runs
    // this for the whole room.
    const users = await Promise.all(
      members.map(async (m) => {
        // A scrubbed ghost (account deletion in flight) is not a member to show.
        const person = await personFor(ctx, lens, m.userId);
        if (!person) return null;
        return {
          // No `email`. Sharing a room with someone is not consent to hand
          // them your address — a public room would have leaked it to every
          // member. users.getProfile serves it to self only.
          ...person,
          role: m.role,
          // When they joined, not who they are — and not redacted with the
          // rest, because it says nothing about the person: everyone in the
          // room can already see the join notice and the roster order.
          //
          // The client settles each member's per-speaker colour in join order
          // so an existing member never has their colour taken by someone who
          // arrived later. Ordering by user id instead (what an older client,
          // or an older backend, falls back to) still agrees across devices;
          // it just reshuffles when the roster grows.
          joinedAt: m.joinedAt,
        };
      })
    );
    return users.filter(Boolean);
  },
});

// Internal query: who, other than [excludeUserId], is in this room. Feeds the
// notification fan-out, which resolves each user's devices itself.
//
// Carries each member's resolved mute (see `mute.ts`) because the rows are
// already in hand and the fan-out has to sort recipients into three buckets:
// people who get the message, people who muted the alert but still want their
// app-icon count moved, and people who muted both and get nothing. Resolved
// here against a single `Date.now()` so every recipient of one message is
// judged against the same instant.
//
// Callers that only want the roster (`revokeMessagePushes`) can ignore the two
// flags — a dismiss push must reach a muted member anyway, since it is silent
// and its whole job is correcting a badge.
//
// `messageId` is optional and, when passed, folds in the existence probe
// `sendMessagePush` used to make as a separate `runQuery` first: two
// sequential reads with no side effect between them are one wasted round trip
// on the hottest push path in the app. `revokeMessagePushes` deliberately
// omits it — it operates on an already-deleted message and must not
// short-circuit on that fact.
export const getMemberIds = internalQuery({
  args: {
    roomId: v.id("rooms"),
    excludeUserId: v.id("users"),
    messageId: v.optional(v.id("messages")),
    /**
     * When true, also resolves what a chat-message push needs beyond the
     * roster: whether the room is a group (not a 1:1 DM) and its name for a
     * subtitle, plus — respecting [excludeUserId]'s own avatar-visibility
     * setting, exactly like the ringer in calls.ts — a resolved avatar URL
     * for each member actually allowed to see it.
     *
     * Optional so `revokeMessagePushes`, which only ever wants the roster,
     * doesn't pay for a lookup it never uses.
     */
    resolvePushContext: v.optional(v.boolean()),
    /**
     * Whispers: only these people. The roster, mute flags and everything else
     * resolve as usual, then are narrowed to this set.
     */
    onlyUserIds: v.optional(v.array(v.id("users"))),
  },
  handler: async (
    ctx,
    { roomId, excludeUserId, messageId, resolvePushContext, onlyUserIds },
  ) => {
    // Two fields ride out on the row this already fetches, so the push can
    // carry enough for the recipient to render the message before the network
    // answers (see `_pushStubs` in lib/data/chat_repository.dart). No extra
    // read: the `get` below was already here purely to answer `exists`.
    let createdAt: number | undefined;
    let plain = false;
    if (messageId !== undefined) {
      const msg = await ctx.db.get(messageId);
      if (!msg) return { exists: false, members: [] };
      createdAt = msg.createdAt;
      // Formatting, mentions and a reply tether do not fit in a push, and a
      // bubble that gained any of them a moment after it appeared would
      // RE-LAY-OUT rather than just repaint. So a message carrying one is
      // announced as it always was and simply is not seeded.
      // A spoiler photo is not seeded either: a stub bubble built from the
      // push knows nothing of the blur, and would have to grow one on arrival.
      plain =
        msg.e2ee !== 1 &&
        !msg.formatting?.length &&
        !msg.mentions?.length &&
        !msg.replyToId &&
        msg.mediaSpoiler !== true;
    }
    // Mute lives on `roomUserState` (C1).
    // A whisper names its people: point reads, not the whole roster.
    const memberRows = onlyUserIds
      ? await muteRosterFor(ctx, roomId, onlyUserIds)
      : await muteRoster(ctx, roomId);
    const now = Date.now();
    const only = onlyUserIds ? new Set(onlyUserIds.map((id) => id.toString())) : null;
    const filtered = memberRows.filter(
      (m) =>
        m.userId.toString() !== excludeUserId.toString() &&
        (only === null || only.has(m.userId.toString())),
    );

    // isGroup mirrors the client's own `ChatRoom.isDm` getter
    // (lib/models/chat_room.dart): a DM's `name` is the internal
    // `dm:regular:<id>:<id>` / `dm:self:<id>` key, never a real title, so
    // "not a dm:-prefixed name" IS the group test — there is no separate
    // `isGroup` column to drift out of sync with it.
    let isGroup = false;
    let roomName: string | undefined;
    // `any`, like the rest of this file's cross-table reads (e.g. `room` a
    // few lines down): `ctx.db.get` on an `Id<"users">` already narrows to
    // `Doc<"users"> | null` on its own, but declaring the var ahead of the
    // conditional that fills it in forces a wider annotation up front.
    let senderRow: any = null;
    let senderAvatarUrl: string | null = null;
    // The room's own picture, for a group banner to be drawn with (iOS's
    // extension, which titles a group message with the room). Unlike the
    // sender's face this is not lensed per recipient — a room's picture is
    // visible to every member by construction — so it can ride the shared
    // payload. Null for a DM, which has no picture of its own.
    let roomAvatarUrl: string | null = null;

    if (resolvePushContext) {
      const room = await ctx.db.get(roomId);
      // Nobody is pushed for a room being deleted. Only here, where the room is
      // read anyway: the dismiss path (no `resolvePushContext`) must still reach
      // everyone, and gains no read.
      if (isTombstoned(room)) return { exists: false, members: [] };
      isGroup = !!room && !room.name.startsWith("dm:");
      roomName = isGroup ? room!.name : undefined;
      if (isGroup && room?.avatarStorageId) {
        roomAvatarUrl = await ctx.storage.getUrl(room.avatarStorageId);
      }

      senderRow = await ctx.db.get(excludeUserId);
      if (senderRow?.avatarStorageId) {
        senderAvatarUrl = await ctx.storage.getUrl(senderRow.avatarStorageId);
      }
    }
    // Read straight off the row rather than through a lens: a lens is built
    // once per VIEWER and tested against many subjects, which is backwards for
    // one sender and many recipients. This is the hottest push path in the app.
    //
    // "public" (the default, see visibility.ts's DEFAULT_LEVEL) needs no lens.
    // "friends" gets the cheap answer: friendship is symmetric, so ONE lens
    // from the sender's side says which recipients are friends. Anyone it
    // does not clear still gets their own lens, which is what catches the
    // guardian bypass — that one only reads from the recipient's side.
    const avatarLevel = levelOf(senderRow, "avatar");
    const senderLens =
      resolvePushContext && senderAvatarUrl && senderRow && avatarLevel === "friends"
        ? await lensFor(ctx, senderRow._id)
        : null;

    const members = [];
    for (const m of filtered) {
      const mute = resolveMute(m, now);
      let avatarVisible = false;
      if (resolvePushContext && senderAvatarUrl && senderRow) {
        if (avatarLevel === "public" || senderLens?.isFriend(m.userId)) {
          avatarVisible = true;
        } else {
          const lens = await lensFor(ctx, m.userId);
          avatarVisible = lens.canSee(senderRow, "avatar");
        }
      }
      members.push({
        userId: m.userId,
        mutesNotifications: mute.notifications,
        mutesBadges: mute.badges,
        avatarVisible,
      });
    }

    return {
      exists: true,
      isGroup,
      roomName,
      roomAvatarUrl,
      senderAvatarUrl,
      createdAt,
      plain,
      members,
    };
  },
});

export const getOrCreateDM = mutation({
  args: {
    userId: v.id("users"),
    friendId: v.id("users"),
    roomType: v.optional(v.string()),
    messageLifetime: v.optional(v.number()),
    // Secret DMs: count the lifetime from "seen" instead of "sent".
    messageClock: v.optional(v.union(v.literal("seen"), v.literal("sent"))),
  },
  handler: async (ctx, { userId, friendId, roomType, messageLifetime, messageClock }) => {
    if (userId.toString() === friendId.toString()) throw new Error("CANNOT_DM_SELF");
    // No DM with an account being deleted (the friendship row outlives the
    // tombstone until the teardown's social step).
    if (!(await getLiveUser(ctx, friendId))) throw new Error("USER_NOT_FOUND");

    // Either party being a child gates the DM: family is always fine, anyone
    // else has to have cleared the guardian relay into an accepted contact.
    await assertChildMayReach(ctx, userId, friendId);
    await assertChildMayReach(ctx, friendId, userId);

    const acceptedForward = await ctx.db
      .query("friendships")
      .withIndex("by_pair", (q) => q.eq("userId", userId).eq("friendId", friendId))
      .first();
    const acceptedReverse = await ctx.db
      .query("friendships")
      .withIndex("by_pair", (q) => q.eq("userId", friendId).eq("friendId", userId))
      .first();

    const isAccepted =
      acceptedForward?.status === "accepted" || acceptedReverse?.status === "accepted";
    if (!isAccepted) throw new Error("FRIENDSHIP_REQUIRED");

    const resolvedRoomType = roomType ?? "Regular Room";
    const roomKey = resolvedRoomType === "Chamber of Secrets" ? "secret" : "regular";
    const ordered = [userId.toString(), friendId.toString()].sort();
    const name = `dm:${roomKey}:${ordered[0]}:${ordered[1]}`;

    // Both "already exists" paths re-seat the two members before handing the
    // id back. A DM's room row outlives either member leaving it — a
    // two-person room only gets wiped when the LAST member goes — so a room
    // found by name here can be one the caller is no longer in. Returning it
    // bare is what left a re-established friendship visible in one chat list
    // and not the other's: `listUserRooms` reads membership rows, and nothing
    // else would ever put the missing one back. `addMembership` is idempotent,
    // so the ordinary case writes nothing.
    const existingByName = await ctx.db
      .query("rooms")
      .withIndex("by_name", (q) => q.eq("name", name))
      .first();
    if (existingByName) {
      await addMembership(ctx, existingByName._id, userId);
      await addMembership(ctx, existingByName._id, friendId);
      return existingByName._id;
    }

    if (roomKey === "regular") {
      const legacyName = `dm:${ordered[0]}:${ordered[1]}`;
      const legacyRoom = await ctx.db
        .query("rooms")
        .withIndex("by_name", (q) => q.eq("name", legacyName))
        .first();
      if (legacyRoom) {
        await addMembership(ctx, legacyRoom._id, userId);
        await addMembership(ctx, legacyRoom._id, friendId);
        return legacyRoom._id;
      }
    }

    // No NEW DM with a system account — deliberately here, below every lookup
    // above, so this is a "create" guard and not an "open" one.
    //
    // Placing it at the top of the handler is the obvious move and it is wrong.
    // The report room's name is exactly the one this function derives, so every
    // return above hands back the room that already exists; refusing early would
    // mean the maintainer tapping MonkeyHub Logs in their friends list got an
    // error instead of the thread they were looking at yesterday.
    //
    // Nothing is lost by allowing that: `ensureReportRoom` builds the room, and
    // this cannot produce a second one for the same pair even without the guard.
    // What the guard stops is a room for a pair that has none — a second system
    // account, or a Chamber of Secrets variant of the report DM, whose
    // `messageLifetime` would delete bug reports on a timer.
    await assertNoSystemAccount(ctx, userId, friendId);

    const dmClock = roomKey === "secret" ? messageClock : undefined;
    if (dmClock === "seen") assertSeenTimer(messageLifetime);
    const roomId = await ctx.db.insert("rooms", {
      name,
      createdBy: userId,
      createdAt: Date.now(),
      isPrivate: true,
      // Counted up by `addMembership` (see `create`).
      memberCount: 0,
      type: resolvedRoomType,
      messageLifetime,
      ...(dmClock !== undefined ? { messageClock: dmClock } : {}),
    });

    await addMembership(ctx, roomId, userId, ROLE_OWNER);
    await addMembership(ctx, roomId, friendId, ROLE_MEMBER);
    if (dmClock === "seen") {
      await syncSecretClock(ctx, await ctx.db.get(roomId), Date.now());
    }

    return roomId;
  },
});

/**
 * The self-chat every account has: a one-member DM-shaped room named
 * `dm:self:<userId>`, pinned to start with. Idempotent — called on every
 * launch from ChatRepository._attach so pre-existing accounts self-heal it
 * too, not just new signups. The early return on an existing room is what
 * makes "pinned to start with" hold: a viewer who unpins or archives it stays
 * unpinned/archived, because this never runs again for them.
 *
 * Built the same way `problemReports.ts`'s `ensureReportRoom` builds the
 * system-account report room, and for the same reason: `getOrCreateDM`
 * throws CANNOT_DM_SELF and assumes two distinct members, neither of which
 * fits a room with exactly one. This function is a deliberate bypass of
 * `getOrCreateDM`, not a variant of it — it must never call
 * `assertChildMayReach`, since that check tests reachability of *someone
 * else* and a child account has no family/friendship row pointing at itself,
 * so calling it here would incorrectly throw CHILD_APPROVAL_REQUIRED on a
 * child's own notes-to-self room.
 */
export const ensureSavedMessagesRoom = mutation({
  args: { userId: v.id("users") },
  returns: v.id("rooms"),
  handler: async (ctx, { userId }) => {
    const name = `dm:self:${userId.toString()}`;

    const existing = await ctx.db
      .query("rooms")
      .withIndex("by_name", (q) => q.eq("name", name))
      .first();
    if (existing) return existing._id;

    const roomId = await ctx.db.insert("rooms", {
      name,
      createdBy: userId,
      createdAt: Date.now(),
      isPrivate: true,
      // Counted up by `addMembership` (see `create`).
      memberCount: 0,
      type: "Regular Room",
      // No messageLifetime — a self-notes chat that erases itself on a timer
      // is the one thing this room must not do (same reasoning as the report
      // room, problemReports.ts).
    });
    // Pinned on day one so it opens at the top of the list, but it's an
    // ordinary per-viewer membership flag from here on: pinRoom/unpinRoom
    // and archiveRoom/unarchiveRoom all accept this room like any other,
    // and room_filter.dart's partitionPinned reads the flag rather than
    // assuming it.
    //
    // Exempt from the room cap: a one-member self-chat, one per account, must
    // not be refused because the user's other rooms filled the quota.
    await addMembership(
      ctx,
      roomId,
      userId,
      ROLE_OWNER,
      { isPinned: true, pinnedAt: Date.now() },
      true,
    );
    return roomId;
  },
});

/**
 * Returns the set of rooms both [userId] and [otherUserId] are members of,
 * split into group rooms vs. the DM (if any). Used by the block-confirm sheet
 * so the blocker can see exactly what will (and won't) be affected.
 */
export const listShared = query({
  args: { userId: v.id("users"), otherUserId: v.id("users") },
  handler: async (ctx, { userId, otherUserId }) => {
    const mine = await ctx.db
      .query("roomMembers")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .collect();
    const groupRooms: any[] = [];
    let hasDm = false;
    for (const m of mine) {
      const otherMembership = await ctx.db
        .query("roomMembers")
        .withIndex("by_room_user", (q) =>
          q.eq("roomId", m.roomId).eq("userId", otherUserId)
        )
        .first();
      if (!otherMembership) continue;
      const room = await ctx.db.get(m.roomId);
      if (!room || isTombstoned(room)) continue;
      if (room.name?.startsWith("dm:")) {
        hasDm = true;
      } else {
        groupRooms.push({
          _id: room._id,
          name: room.name,
          memberCount: room.memberCount,
          avatarStorageId: room.avatarStorageId,
          isPrivate: room.isPrivate,
          type: room.type,
        });
      }
    }
    return { groupRooms, hasDm };
  },
});
