import { internalMutation } from "./dbHooks";
import { E2EE_NO_CONTENT } from "./e2eeRead";
import { internal } from "./_generated/api";
import { mutation, query } from "./functions";
import { internalQuery } from "./_generated/server";
import { v } from "convex/values";
import { removeMessageAndFanout } from "./messages";
import { removeMembership } from "./roomAdmin";
import {
  MOD_NOTICE_PREFIX,
  REPORTER_USERNAME,
  SUPPORT_DISPLAY_NAME,
  SUPPORT_USERNAME,
  isModerationStaff,
  isSystemAccount,
  isSystemRoom,
} from "./systemAccount";
import { postOutcome } from "./moderationCore";
import { ensureSystemAccount } from "./systemRooms";
import { getLiveUser, isTombstoned, startUserDeletion } from "./deletionCore";
import { isSecretRoom } from "./vanishCore";
import { deleteMomentCore } from "./momentCleanup";
import { deleteCommentCore } from "./momentComments";
import { REPORT_RETENTION_MS } from "./users";
import { markOffline } from "./presenceCore";
import { SESSION_LIVE_CAP, liftAccountBans, recordAccountBans } from "./sessionCore";
import { ageBand, ageInYears, assertValidBirth } from "./ageCore";

/** Sessions revoked per transaction; a full page schedules the continuation. */
const SUSPEND_SESSIONS_MAX = SESSION_LIVE_CAP * 2;

/**
 * Keep revoking a suspended account's live sessions, a page at a time, for
 * legacy accounts that hold more than one page. Stops when none are live, or
 * when the ban was lifted meanwhile.
 */
export const revokeSuspendedSessions = internalMutation({
  args: { userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { userId }) => {
    const user = await ctx.db.get(userId);
    if (!user || user.suspendedAt === undefined) return null;
    const now = Date.now();
    const rows = await ctx.db
      .query("sessions")
      .withIndex("by_user_live_seen", (q) =>
        q.eq("userId", userId).eq("revokedAt", undefined),
      )
      .take(SUSPEND_SESSIONS_MAX);
    for (const s of rows) {
      await ctx.db.patch(s._id, { revokedAt: now, revokedReason: "suspended" });
    }
    if (rows.length === SUSPEND_SESSIONS_MAX) {
      await ctx.scheduler.runAfter(0, internal.moderation.revokeSuspendedSessions, { userId });
    }
    return null;
  },
});

/**
 * What a moderator can do from a report card in the moderation room.
 *
 * The promise behind it is the one App Store Guideline 1.2 asks for and the
 * report sheet makes to the user: reports are reviewed, and objectionable
 * content and abusive users are acted on, within 24 hours. These are the
 * actions: remove the reported message for everyone, ban (suspend) the person
 * — reversibly — or dismiss the report. Each updates the `reports` row and
 * posts a one-line outcome under the card, so the room doubles as the audit
 * log of what was decided. The line is signed "MonkeyHub", never a
 * username: who pressed the button is recorded on the report row
 * (`actionedBy`), not broadcast.
 *
 * ── Who may act ─────────────────────────────────────────────────────────────
 *
 * Staff only, decided HERE against `moderationStaffUsernames()` and the
 * caller's own row — never against room membership, which the client shows
 * the buttons from but which is a row a bug could create. A caller who is not
 * staff gets NOT_AUTHORIZED whatever card id they hold.
 */

export const ERR_NOT_STAFF = "NOT_AUTHORIZED";
export const ERR_REPORT_NOT_FOUND = "REPORT_NOT_FOUND";
/** Banning a moderator or a system account is refused. */
export const ERR_CANT_BAN = "CANT_BAN_ACCOUNT";

async function assertStaff(ctx: any, userId: any) {
  const me = await ctx.db.get(userId);
  if (!isModerationStaff(me)) throw new Error(ERR_NOT_STAFF);
  return me;
}

/**
 * Suspends [targetId]: blocks sign-in and every live session, hides the
 * account from search, and takes it out of every public room.
 *
 * Sessions are REVOKED, not merely refused, so the push senders (which read
 * live sessions) stop ringing the banned person's handsets too. Their next
 * call answers ACCOUNT_SUSPENDED, which the client shows on the login screen
 * — see `sessionCore.requireSession`.
 *
 * Private rooms and DMs are left alone: the people in those chose this person
 * and can block or remove them themselves, and wiping someone's private
 * history is not reversible the way a ban must be. Public rooms are where a
 * stranger meets them, so those memberships go (through the same teardown as
 * an admin removing them, which re-seats ownership if they held it).
 */
export async function suspendAccount(ctx: any, targetId: any, byId: any) {
  const target = await ctx.db.get(targetId);
  if (!target) throw new Error("USER_NOT_FOUND");
  if (isSystemAccount(target) || isModerationStaff(target)) {
    throw new Error(ERR_CANT_BAN);
  }
  const now = Date.now();
  await ctx.db.patch(targetId, {
    suspendedAt: now,
    suspendedBy: byId,
  });
  const sessions = await ctx.db
    .query("sessions")
    .withIndex("by_user_live_seen", (q: any) =>
      q.eq("userId", targetId).eq("revokedAt", undefined),
    )
    .take(SUSPEND_SESSIONS_MAX);
  for (const s of sessions) {
    await ctx.db.patch(s._id, { revokedAt: now, revokedReason: "suspended" });
  }
  if (sessions.length === SUSPEND_SESSIONS_MAX) {
    await ctx.scheduler.runAfter(0, internal.moderation.revokeSuspendedSessions, {
      userId: targetId,
    });
  }
  // Password accounts have no Apple/Google identity to remember the ban by:
  // keep hashes of the install secret and email so a new username cannot be
  // signed up from the same install (sessionCore.recordAccountBans).
  await recordAccountBans(ctx, targetId, target.email);
  await markOffline(ctx, targetId, { now });
  await leavePublicRooms(ctx, targetId);
}

/**
 * Takes [userId] out of every public room, through the same teardown as an
 * admin removing them (which re-seats ownership if they held it). Private
 * rooms and DMs are left alone; see [suspendAccount] for why.
 */
async function leavePublicRooms(ctx: any, userId: any) {
  const memberships = await ctx.db
    .query("roomMembers")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .collect();
  for (const m of memberships) {
    const room = await ctx.db.get(m.roomId);
    if (!room || room.isPrivate !== false || isSystemRoom(room)) continue;
    await removeMembership(ctx, room._id, userId);
  }
}

// ── Age ─────────────────────────────────────────────────────────────────────
//
// Rules and numbers live in `ageCore.ts`. What lives here is what happens to an
// existing account that comes out under 13, and the two things staff can do
// about an age, both run from the CLI with the admin key:
//
//   npx convex run moderation:staffResetAge \
//     '{"username":"…","by":"<staff handle>","reason":"…"}'
//   npx convex run moderation:staffLowerAge \
//     '{"username":"…","by":"<staff handle>","birthYear":2014,"birthMonth":3}'
//
// The lawful shape (decided 2026-11-17): the person's own age is locked once
// given. Staff may clear it ONCE per account so the person enters it again
// (a typo, an adult who slipped), and may always make it younger, never older.
// No ID or photo is ever asked for: that is more sensitive data, from children,
// than the check is worth.

/**
 * Restricts [userId] for age: every session revoked with reason "age", offline,
 * out of public rooms, hidden from search. The age stays on the row so staff can
 * see what was entered. Reversible by [staffResetAge]; deletable by the person
 * (`auth.deleteSuspendedAccount` and the Apple/Google twin accept it).
 *
 * Not a ban: no install or email hashes are recorded, because a parent creating
 * a family account on the same phone is exactly what we want to happen next.
 */
export async function restrictForAge(ctx: any, userId: any) {
  const user = await ctx.db.get(userId);
  if (!user) throw new Error("USER_NOT_FOUND");
  if (user.ageRestrictedAt !== undefined) return;
  const now = Date.now();
  await ctx.db.patch(userId, { ageRestrictedAt: now });
  await revokeLiveSessions(ctx, userId, "age", now);
  await markOffline(ctx, userId, { now });
  await leavePublicRooms(ctx, userId);
}

/** One page of [userId]'s live sessions revoked for [reason]; a full page
 * schedules [revokeAgeRestrictedSessions] for the rest. */
async function revokeLiveSessions(ctx: any, userId: any, reason: "age", now: number) {
  const rows = await ctx.db
    .query("sessions")
    .withIndex("by_user_live_seen", (q: any) =>
      q.eq("userId", userId).eq("revokedAt", undefined),
    )
    .take(SUSPEND_SESSIONS_MAX);
  for (const s of rows) {
    await ctx.db.patch(s._id, { revokedAt: now, revokedReason: reason });
  }
  if (rows.length === SUSPEND_SESSIONS_MAX) {
    await ctx.scheduler.runAfter(0, internal.moderation.revokeAgeRestrictedSessions, {
      userId,
    });
  }
}

/** The continuation of [revokeLiveSessions]. Stops once none are live, or when
 * the restriction was lifted meanwhile. */
export const revokeAgeRestrictedSessions = internalMutation({
  args: { userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { userId }) => {
    const user = await ctx.db.get(userId);
    if (!user || user.ageRestrictedAt === undefined) return null;
    await revokeLiveSessions(ctx, userId, "age", Date.now());
    return null;
  },
});

async function userByHandle(ctx: any, username: string) {
  const user = await ctx.db
    .query("users")
    .withIndex("by_username", (q: any) => q.eq("username", username))
    .first();
  if (!user || isTombstoned(user)) throw new Error("USER_NOT_FOUND");
  if (isSystemAccount(user)) throw new Error("SYSTEM_ACCOUNT");
  if (user.accountType === "child") throw new Error(ERR_AGE_CHILD_ACCOUNT);
  return user;
}

/** Family accounts carry the guardian's answer; the guardian changes it. */
export const ERR_AGE_CHILD_ACCOUNT = "AGE_CHILD_ACCOUNT";
/** The account already had its one reset. */
export const ERR_AGE_RESET_USED = "AGE_RESET_USED";
/** [staffLowerAge] was given a date that makes the person older. */
export const ERR_AGE_NOT_LOWER = "AGE_NOT_LOWER";

/**
 * The one reset an account gets: clears the age (and any restriction it caused)
 * so the person enters it again on their next sign-in, with the confirm step.
 * Records who, when and why on the row; a second call answers AGE_RESET_USED.
 * Sessions stay revoked: the person signs in again, like after an unban.
 */
export const staffResetAge = internalMutation({
  args: { username: v.string(), by: v.string(), reason: v.string() },
  returns: v.null(),
  handler: async (ctx, { username, by, reason }) => {
    const user = await userByHandle(ctx, username);
    if (!by.trim() || !reason.trim()) throw new Error("REASON_REQUIRED");
    if (user.ageResetAt !== undefined) throw new Error(ERR_AGE_RESET_USED);
    await ctx.db.patch(user._id, {
      birthYear: undefined,
      birthMonth: undefined,
      ageGivenAt: undefined,
      ageRestrictedAt: undefined,
      ageResetAt: Date.now(),
      ageResetBy: by.trim(),
      ageResetReason: reason.trim(),
    });
    return null;
  },
});

/**
 * Makes the stored age younger (the person says they are younger than they
 * entered). Always allowed, any number of times, because it only ever moves
 * towards more protection; a date that makes them older is refused
 * (AGE_NOT_LOWER, use [staffResetAge]). Comes out under 13 → restricted.
 */
export const staffLowerAge = internalMutation({
  args: {
    username: v.string(),
    by: v.string(),
    birthYear: v.number(),
    birthMonth: v.number(),
  },
  returns: v.object({ restricted: v.boolean() }),
  handler: async (ctx, { username, by, birthYear, birthMonth }) => {
    const user = await userByHandle(ctx, username);
    if (!by.trim()) throw new Error("REASON_REQUIRED");
    assertValidBirth(birthYear, birthMonth);
    if (user.birthYear !== undefined && user.birthMonth !== undefined) {
      const was = user.birthYear * 12 + user.birthMonth;
      if (birthYear * 12 + birthMonth < was) throw new Error(ERR_AGE_NOT_LOWER);
    }
    await ctx.db.patch(user._id, {
      birthYear,
      birthMonth,
      ageGivenAt: user.ageGivenAt ?? Date.now(),
    });
    const restricted = ageBand(ageInYears(birthYear, birthMonth)) !== "ok";
    if (restricted) await restrictForAge(ctx, user._id);
    return { restricted };
  },
});

/** Lifts a suspension. Sessions stay revoked; the person signs in again. */
export async function unsuspendAccount(ctx: any, targetId: any) {
  const target = await ctx.db.get(targetId);
  if (!target) throw new Error("USER_NOT_FOUND");
  if (target.suspendedAt === undefined) return;
  // A deleted (or deleting) suspended account keeps its ban for good: its
  // install/identity rows must not be lifted by a stray unban.
  if (target.deletingAt !== undefined) throw new Error("USER_NOT_FOUND");
  await ctx.db.patch(targetId, { suspendedAt: undefined, suspendedBy: undefined });
  await liftAccountBans(ctx, targetId);
}

/**
 * Sets `userBanned` on every report card about [userId], so each one offers
 * Ban or Unban to match the account as it is now, not as it was when that
 * card was posted. Every card, not only the one acted on: a second report
 * about someone already banned must not offer to ban them again.
 */
async function syncCardBanState(ctx: any, userId: any, banned: boolean) {
  const reports = await ctx.db
    .query("reports")
    .withIndex("by_reportedUser", (q: any) => q.eq("reportedUserId", userId))
    .collect();
  for (const r of reports) {
    const card = r.cardMessageId ? await ctx.db.get(r.cardMessageId) : null;
    if (!card?.moderationCard || card.moderationCard.userBanned === banned) continue;
    await ctx.db.patch(card._id, {
      moderationCard: { ...card.moderationCard, userBanned: banned },
    });
  }
}

/**
 * Sets `hasContent` on every card about the moment or comment [targetId], so
 * a second report about something already removed stops offering Remove.
 */
async function syncCardContentState(
  ctx: any,
  targetType: string,
  targetId: string,
  hasContent: boolean,
) {
  const reports = await ctx.db
    .query("reports")
    .withIndex("by_target", (q: any) =>
      q.eq("targetType", targetType).eq("targetId", targetId),
    )
    .take(100);
  for (const r of reports) {
    const card = r.cardMessageId ? await ctx.db.get(r.cardMessageId) : null;
    if (!card?.moderationCard || card.moderationCard.hasContent === hasContent) {
      continue;
    }
    await ctx.db.patch(card._id, {
      moderationCard: { ...card.moderationCard, hasContent },
    });
  }
}

/**
 * The one moderator mutation. One entry point with an `action` rather than
 * four mutations, so the staff check, the report lookup and the outcome line
 * cannot be forgotten by whichever action is added fifth.
 */
export const act = mutation({
  // Identity from the session (the auth wrapper injects `userId`); the app
  // sends only reportId + action, and declaring `userId` here made every
  // staff action fail validation.
  args: {
    reportId: v.id("reports"),
    action: v.union(
      v.literal("removeMessage"),
      v.literal("removeContent"),
      v.literal("ban"),
      v.literal("unban"),
      v.literal("dismiss"),
    ),
  },
  returns: v.object({ ok: v.boolean(), outcome: v.string() }),
  handler: async (ctx, { userId, reportId, action }) => {
    await assertStaff(ctx, userId);
    const report = await ctx.db.get(reportId);
    if (!report) throw new Error(ERR_REPORT_NOT_FOUND);
    let outcome: string;

    switch (action) {
      case "removeMessage": {
        const msg = report.messageId ? await ctx.db.get(report.messageId) : null;
        if (msg) {
          // Never a message in the moderation room itself: the card's own
          // evidence is not what anybody reported.
          const room = await ctx.db.get(msg.roomId);
          if (isSystemRoom(room)) throw new Error(ERR_NOT_STAFF);
          await removeMessageAndFanout(ctx, msg, msg._id);
          outcome = "✅ Message removed for everyone by MonkeyHub.";
        } else {
          outcome = "ℹ️ Message was already gone. Checked by MonkeyHub.";
        }
        break;
      }
      case "removeContent": {
        // A reported moment or comment, through the same delete cores the
        // author's own delete uses, so children and files go with it. The
        // author's account may be mid-deletion; nothing here reads it. The
        // card's excerpt is its own text and stays as the evidence.
        if (report.targetType !== "moment" && report.targetType !== "comment") {
          throw new Error("NOT_REMOVABLE");
        }
        const isMoment = report.targetType === "moment";
        const id = ctx.db.normalizeId(
          isMoment ? "moments" : "momentComments",
          report.targetId,
        );
        const row = id ? await ctx.db.get(id) : null;
        if (row) {
          if (isMoment) await deleteMomentCore(ctx, row);
          else await deleteCommentCore(ctx, row);
        }
        await syncCardContentState(ctx, report.targetType, report.targetId, false);
        const noun = isMoment ? "Moment" : "Comment";
        outcome = row
          ? `✅ ${noun} removed for everyone by MonkeyHub.`
          : `ℹ️ ${noun} was already gone. Checked by MonkeyHub.`;
        break;
      }
      case "ban": {
        if (!report.reportedUserId) throw new Error("USER_NOT_FOUND");
        await suspendAccount(ctx, report.reportedUserId, userId);
        await syncCardBanState(ctx, report.reportedUserId, true);
        const u = await ctx.db.get(report.reportedUserId);
        outcome = `⛔ @${u?.username ?? "unknown"} was banned by MonkeyHub. Long-press the card to unban.`;
        break;
      }
      case "unban": {
        if (!report.reportedUserId) throw new Error("USER_NOT_FOUND");
        await unsuspendAccount(ctx, report.reportedUserId);
        await syncCardBanState(ctx, report.reportedUserId, false);
        const u = await ctx.db.get(report.reportedUserId);
        outcome = `↩️ @${u?.username ?? "unknown"} was unbanned by MonkeyHub.`;
        break;
      }
      case "dismiss": {
        outcome = "🗂 Dismissed by MonkeyHub. No action taken.";
        break;
      }
    }

    await ctx.db.patch(reportId, {
      status: action === "dismiss" ? "dismissed" : "actioned",
      action,
      actionedBy: userId,
      actionedAt: Date.now(),
    });
    await postOutcome(ctx, report, outcome);
    return { ok: true, outcome };
  },
});

/**
 * Deletes moderation-room messages older than the report retention period.
 *
 * The evidence snapshot outlives its source on purpose (a self-destructing
 * message that was reported must still be readable by whoever reviews it), so
 * it needs a lifetime of its own, and the one already published for reports —
 * 24 months — is the honest one. Through `removeMessageAndFanout`, so evidence
 * media is released exactly when nothing else points at it.
 *
 * Batched at 100 per day; the room is low-traffic, so a backlog drains fast.
 */
export const gcExpiredEvidence = internalMutation({
  args: {},
  returns: v.null(),
  handler: async (ctx) => {
    const account = await ctx.db
      .query("users")
      .withIndex("by_username", (q) => q.eq("username", REPORTER_USERNAME))
      .first();
    if (!account || !isSystemAccount(account)) return null;
    const memberships = await ctx.db
      .query("roomMembers")
      .withIndex("by_user", (q) => q.eq("userId", account._id))
      .collect();
    const cutoff = Date.now() - REPORT_RETENTION_MS;
    for (const m of memberships) {
      const room = await ctx.db.get(m.roomId);
      if (!isSystemRoom(room)) continue;
      const old = await ctx.db
        .query("messages")
        .withIndex("by_room_time", (q) =>
          q.eq("roomId", m.roomId).lt("createdAt", cutoff),
        )
        .take(100);
      for (const msg of old) await removeMessageAndFanout(ctx, msg, msg._id);
    }
    return null;
  },
});

/**
 * The evidence snapshot kept on a report, for staff. Survives the deletion of
 * the reported content and of the account that wrote it (the report owns its
 * text and its file), until the report itself expires. `mediaUrl` is null when
 * there was no media, or the file is already gone.
 */
export const reportEvidence = query({
  args: { userId: v.id("users"), reportId: v.id("reports") },
  returns: v.union(
    v.null(),
    v.object({
      status: v.string(),
      reason: v.string(),
      createdAt: v.number(),
      evidence: v.any(),
      mediaUrl: v.union(v.string(), v.null()),
      posterUrl: v.union(v.string(), v.null()),
    }),
  ),
  handler: async (ctx, { userId, reportId }) => {
    await assertStaff(ctx, userId);
    const r = await ctx.db.get(reportId);
    if (!r) return null;
    const url = async (id: any) => (id ? await ctx.storage.getUrl(id) : null);
    return {
      status: r.status ?? "open",
      reason: r.reason,
      createdAt: r.createdAt,
      evidence: r.evidence ?? null,
      mediaUrl: await url(r.evidenceMediaStorageId),
      posterUrl: await url(r.evidencePosterStorageId),
    };
  },
});

/** The account notices are posted from; created on first use, no room. */
const SUPPORT_SPEC = {
  username: SUPPORT_USERNAME,
  displayName: SUPPORT_DISPLAY_NAME,
} as const;

/** Longest staff notice, in characters. A notice is a sentence or two. */
const MAX_NOTICE_CHARS = 600;

/**
 * Post a staff notice into a chat: one `type: "system"` line from the
 * MonkeyHub Support account, read by every member. Staff-only by being
 * internal: it runs from the CLI with the deployment's admin key, never from an
 * app.
 *
 *   npx convex run moderation:postNotice '{"roomId":"…","text":"We detected …"}'
 *
 * The content is [MOD_NOTICE_PREFIX] + [text], which `messages.send` refuses
 * from anyone else. The account is not added to the room: the line is a fact
 * about the room, not a member speaking. The insert goes through the write
 * hooks, so it takes the next `seq` and counts as unread for every member like
 * any message; no push is sent.
 *
 * Cost: 2 reads (room, support account by handle) + 1 insert + 1 room patch;
 * every member's chat list and the open room re-run once. Idle cost 0.
 */
export const postNotice = internalMutation({
  args: { roomId: v.id("rooms"), text: v.string() },
  returns: v.id("messages"),
  handler: async (ctx, { roomId, text }) => {
    const body = text.trim();
    if (!body) throw new Error("EMPTY_NOTICE");
    if (body.length > MAX_NOTICE_CHARS) throw new Error("NOTICE_TOO_LONG");
    const room = await ctx.db.get(roomId);
    if (!room || isTombstoned(room)) throw new Error("ROOM_NOT_FOUND");
    if (isSystemRoom(room)) throw new Error("SYSTEM_ROOM");
    // A self-destructing room would delete the notice on its own clock.
    if (isSecretRoom(room) || room.messageLifetime) {
      throw new Error("NOTICE_NOT_ALLOWED_IN_SECRET_ROOM");
    }
    const supportId = await ensureSystemAccount(ctx, SUPPORT_SPEC);
    const now = Date.now();
    const messageId = await ctx.db.insert("messages", {
      roomId,
      userId: supportId,
      content: MOD_NOTICE_PREFIX + body,
      createdAt: now,
      type: "system",
    });
    await ctx.db.patch(roomId, {
      lastMessage: MOD_NOTICE_PREFIX + body,
      lastMessageTime: now,
      lastMessageSenderId: supportId,
    });
    return messageId;
  },
});

/** Most messages [roomTail] returns. */
const ROOM_TAIL_MAX = 200;

/**
 * The newest messages of one room as plain lines, for staff checking a
 * reported chat from the CLI. Internal, so only the deployment's admin key can
 * run it, and read-only. `--watch` keeps it live:
 *
 *   npx convex run --watch moderation:roomTail '{"roomId":"…"}'
 *
 * Bounded (R4): one `by_room_time` page plus one point read per distinct
 * author. Media comes back as a storage URL.
 */
export const roomTail = internalQuery({
  args: { roomId: v.id("rooms"), limit: v.optional(v.number()) },
  returns: v.array(v.string()),
  handler: async (ctx, { roomId, limit }) => {
    const n = Math.max(1, Math.min(limit ?? 50, ROOM_TAIL_MAX));
    const rows = await ctx.db
      .query("messages")
      .withIndex("by_room_time", (q) => q.eq("roomId", roomId))
      .order("desc")
      .take(n);
    const handles = new Map<string, string>();
    const lines: string[] = [];
    for (const m of rows.reverse()) {
      const key = m.userId.toString();
      if (!handles.has(key)) {
        handles.set(key, (await ctx.db.get(m.userId))?.username ?? "?");
      }
      const at = new Date(m.createdAt).toISOString().slice(0, 16).replace("T", " ");
      const media = m.mediaStorageId && m.e2ee !== 1 ? await ctx.storage.getUrl(m.mediaStorageId) : null;
      const parts = [
        `${at} @${handles.get(key)} [${m.type ?? "text"}]`,
        m.e2ee === 1 ? E2EE_NO_CONTENT : m.content,
        m.fileName ? `(${m.fileName})` : "",
        media ?? "",
      ];
      lines.push(parts.filter(Boolean).join(" "));
    }
    return lines;
  },
});

/**
 * Delete an account as staff, from the CLI with the admin key:
 *
 *   npx convex run moderation:staffDeleteAccount '{"username":"…"}'
 *
 * The same teardown as a self-serve delete (`deletionCore.startUserDeletion`:
 * scrub the row, revoke sessions, queue the engine, which removes every
 * related row in bounded slices), logged with reason "staff". Refuses system
 * and staff accounts. A child is deleted directly; a guardian whose child is
 * still live is refused, so delete the child first (no child is left with
 * nobody). Returns the deletion job id.
 */
export const staffDeleteAccount = internalMutation({
  args: { username: v.string() },
  returns: v.union(v.id("deletions"), v.null()),
  handler: async (ctx, { username }) => {
    const user = await ctx.db
      .query("users")
      .withIndex("by_username", (q) => q.eq("username", username))
      .first();
    if (!user) throw new Error("USER_NOT_FOUND");
    if (isSystemAccount(user)) throw new Error("SYSTEM_ACCOUNT");
    if (isModerationStaff(user)) throw new Error("STAFF_ACCOUNT");
    const children = await ctx.db
      .query("guardianships")
      .withIndex("by_guardian", (q) => q.eq("guardianId", user._id))
      .take(20);
    for (const link of children) {
      if (await getLiveUser(ctx, link.childId)) throw new Error("HAS_LIVE_CHILD");
    }
    return await startUserDeletion(ctx, user._id, { reason: "staff" });
  },
});

/**
 * Everything a set of accounts has posted, for a staff case review: every chat
 * they are in (all messages, from anyone, so replies read in context), their
 * feed posts with comments, and their devices. Internal and read-only; the
 * local report generator (`backend/tools/case_report.py`) calls it with the admin key.
 *
 * Bounded: at most 10 accounts, 50 chats each, 500 messages per chat, 200
 * posts per account, 100 comments per post.
 */
export const caseFile = internalQuery({
  args: { usernames: v.array(v.string()) },
  returns: v.any(),
  handler: async (ctx, { usernames }) => {
    if (usernames.length > 10) throw new Error("TOO_MANY");
    const handles = new Map<string, string>();
    const handleOf = async (id: any) => {
      const key = id.toString();
      if (!handles.has(key)) handles.set(key, ((await ctx.db.get(id)) as any)?.username ?? "?");
      return handles.get(key)!;
    };
    const url = async (id: any) => (id ? await ctx.storage.getUrl(id) : null);

    const people: any[] = [];
    const roomIds = new Set<string>();
    for (const username of usernames) {
      const u = await ctx.db
        .query("users")
        .withIndex("by_username", (q) => q.eq("username", username))
        .first();
      if (!u) continue;
      handles.set(u._id.toString(), u.username ?? "?");
      const devices = await ctx.db
        .query("userDevices")
        .withIndex("by_user", (q: any) => q.eq("userId", u._id))
        .take(20);
      const memberships = await ctx.db
        .query("roomMembers")
        .withIndex("by_user", (q) => q.eq("userId", u._id))
        .take(50);
      for (const m of memberships) roomIds.add(m.roomId.toString());
      const moments = await ctx.db
        .query("moments")
        .withIndex("by_user_created", (q) => q.eq("userId", u._id))
        .order("desc")
        .take(200);
      const posts: any[] = [];
      for (const p of moments) {
        const comments = await ctx.db
          .query("momentComments")
          .withIndex("by_moment_created", (q) => q.eq("momentId", p._id))
          .take(100);
        const lines: any[] = [];
        for (const c of comments) {
          lines.push({
            at: c.createdAt ?? c._creationTime,
            by: await handleOf(c.userId),
            text: (c as any).text ?? (c as any).content ?? "",
          });
        }
        posts.push({
          at: p.createdAt,
          expiresAt: p.expiresAt,
          caption: p.caption ?? "",
          kind: p.mediaKind ?? null,
          url: await url(p.mediaStorageId),
          comments: lines,
        });
      }
      people.push({
        username: u.username,
        name: u.name ?? "",
        createdAt: u.createdAt,
        avatarUrl: await url(u.avatarStorageId),
        devices: devices.map((d: any) => ({
          name: d.deviceName ?? "",
          platform: d.platform ?? "",
          locale: d.locale ?? "",
          tzOffsetMinutes: d.tzOffsetMinutes ?? null,
          lastSeenAt: d.lastSeenAt ?? null,
        })),
        posts,
      });
    }

    const chats: any[] = [];
    for (const rid of roomIds) {
      const room: any = await ctx.db.get(rid as any);
      if (!room || isTombstoned(room)) continue;
      const roster = await ctx.db
        .query("roomMembers")
        .withIndex("by_room_user", (q: any) => q.eq("roomId", room._id))
        .take(50);
      const members: string[] = [];
      for (const r of roster) members.push(await handleOf(r.userId));
      const rows = await ctx.db
        .query("messages")
        .withIndex("by_room_time", (q) => q.eq("roomId", room._id))
        .take(500);
      if (rows.length === 0) continue;
      const messages: any[] = [];
      for (const m of rows) {
        messages.push({
          at: m.createdAt,
          by: await handleOf(m.userId),
          type: m.type ?? "text",
          content: m.e2ee === 1 ? E2EE_NO_CONTENT : m.content,
          fileName: m.fileName ?? null,
          mimeType: m.mimeType ?? null,
          // An encrypted blob is useless to a reviewer; do not hand out its URL.
          url: m.e2ee === 1 ? null : await url(m.mediaStorageId),
        });
      }
      const isDm = typeof room.name === "string" && room.name.startsWith("dm:");
      chats.push({ name: isDm ? null : room.name, isDm, members, messages });
    }
    return { generatedAt: Date.now(), people, chats };
  },
});
