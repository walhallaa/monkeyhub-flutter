import { internalQuery } from "./_generated/server";
import { internalMutation } from "./dbHooks";
import { mutation, query } from "./functions";
import { internal } from "./_generated/api";
import { v } from "convex/values";
import { DELIVERY_MEMBER_LIMIT } from "./receiptToken";
import type { Doc, Id } from "./_generated/dataModel";
import {
  ACCOUNT_CHILD,
  ERR_APPROVAL_REQUIRED,
  ERR_NOT_ALLOWED,
  LOCATION_POLICY_FLAG,
  childMayUseRoom,
  childPolicyOf,
  childPolicyOfUser,
} from "./childGuard";
import {
  attachFile,
  releaseFile,
  releaseMessageBlobs,
  releaseRowFiles,
  claimUpload,
  discardUpload,
  isMicroPoster,
} from "./files";
import { attachShared } from "./fileShare";
import { deleteCapped, enqueueDeletion, getLiveRoom, tuning } from "./deletionCore";
import { forkInteraction, purgeInteraction } from "./interactionCore";
import { purgeChallengeForMessage, purgeMatchForMessage } from "./matchCore";
import { lensFor, seenVisibilityOf } from "./visibility";
import {
  appendReceiptMove,
  receiptTimeAt,
} from "./receipts";
import { scheduleReadDismiss } from "./readDismiss";
import {
  assertRoomAllows,
  postKindOf,
  type PostKind,
  type RoomAction,
} from "./roomPolicy";
import { ERR_FILTER_BLOCKED, hasHit } from "./contentFilter";
import { FilterBlockedError, screenAndReport } from "./moderationCore";
import { MOD_NOTICE_PREFIX, isSystemAccount, isSystemRoom } from "./systemAccount";
import { canReadRoom } from "./roomAccess";
import { E2EE_ROOM_PREVIEW, isE2eeRow, plainContentOf, readerFor, shapeForReader } from "./e2eeRead";
import { noteEngaged } from "./engagement";
import { receiptOf, receiptRoster, stateOf } from "./roomState";
import { ERR_RATE_LIMITED, consume } from "./rateLimit";
import { recordMentions } from "./mentions";
import { alertBurstStep } from "./alertBurst";
import {
  VANISH_PREVIEW,
  isSeenClockRoom,
  isVanishRoom,
  vanishAfterRead,
  vanishExpired,
  vanishUntilFor,
} from "./vanishCore";
import {
  WHISPER_RECOMPUTE_SCAN,
  ERR_WHISPER_NO_FORWARD,
  assertReplyStaysInside,
  canSeeMessage,
  guardWhisper,
  isWhisper,
  noteWhisperEdited,
  noteWhisperRemoved,
  noteWhisperSent,
  whisperAudience,
} from "./whisperCore";

// ── Delivery-receipt tuning ─────────────────────────────────────────────────

/**
 * Largest room that still reports delivery — the second tick's fan-out cap.
 *
 * Sized to cover real group chats and nothing beyond them. Past this, a
 * `roomMembers` patch re-runs `getReadState` for every member, so the write
 * gets steadily more expensive while the thing it claims ("at least one other
 * device has this") gets steadily less informative, until in a public room of
 * hundreds it is true the instant a message is sent and worth nothing.
 *
 * Rooms above the line simply stay on one tick; nothing else about them
 * changes. Mirrored client-side in `ChatRepository.kDeliveryMemberLimit` so the
 * call is skipped before the round trip — keep the two in step.
 */

/** Longest message, in UTF-16 units. Generous: Telegram stops at 4096. */
export const MAX_CONTENT_CHARS = 8000;
export const ERR_TOO_LONG = "MESSAGE_TOO_LONG";

/**
 * Thrown when a PLAINTEXT write targets an end-to-end encrypted room. An old
 * build that sends text into such a room gets this as an ordinary failed send
 * (every build treats a non-transient server error as a failed bubble, never a
 * crash and never a retry loop). Decision 2026-12-06, docs/design/e2ee.html 24.
 */
export const ERR_E2EE_PLAINTEXT = "E2EE_PLAINTEXT_REFUSED";

/**
 * What a plaintext writer may still post into an E2EE room: game, poll and
 * challenge rows, which the design labels "not encrypted" until phase 3
 * (docs/design/e2ee.html 9). Everything else a person can type or attach
 * (text, media, voice, location, GIF, sticker, system) must arrive as `ct`
 * through `e2eeSend.sendEncrypted`. Server-authored rows (calls, huddle, vanish,
 * moderator notice) insert directly and never come through `sendCore`.
 */
export const E2EE_PLAINTEXT_TYPES: ReadonlySet<string> = new Set([
  "gameMove",
  "game",
  "challenge",
  "poll",
  "checklist",
  "event",
]);
/** Per user: a burst a person can type, and an hour a person can sustain. */
export const MAX_SENDS_PER_10S = 30;
export const MAX_SENDS_PER_HOUR = 1500;
export const MAX_EDITS_PER_MINUTE = 30;
/** Rooms up to this size let any member use @everyone. */
const EVERYONE_OPEN_MAX_MEMBERS = 20;
/** Read-cursor moves per user per minute, across every room. */
const MAX_READS_PER_MINUTE = 240;

/** Spends [count] sends from [userId]'s budget, or refuses. */
export async function throttleSend(ctx: any, userId: any, count: number) {
  // Both fixed windows (10 s and 1 h) live in ONE row per user, so a send is
  // one write, not two. Same semantics as two `consume` calls per send.
  const now = Date.now();
  const row = await ctx.db
    .query("sendBuckets")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .first();
  let shortStart = row?.shortStart ?? now;
  let shortCount = row?.shortCount ?? 0;
  let hourStart = row?.hourStart ?? now;
  let hourCount = row?.hourCount ?? 0;
  for (let i = 0; i < count; i++) {
    if (now - shortStart >= 10 * 1000) {
      shortStart = now;
      shortCount = 0;
    } else if (shortCount >= MAX_SENDS_PER_10S) {
      throw new Error(ERR_RATE_LIMITED);
    }
    shortCount++;
    if (now - hourStart >= 60 * 60 * 1000) {
      hourStart = now;
      hourCount = 0;
    } else if (hourCount >= MAX_SENDS_PER_HOUR) {
      throw new Error(ERR_RATE_LIMITED);
    }
    hourCount++;
  }
  if (row) {
    await ctx.db.patch(row._id, { shortStart, shortCount, hourStart, hourCount });
  } else {
    await ctx.db.insert("sendBuckets", {
      userId,
      shortStart,
      shortCount,
      hourStart,
      hourCount,
    });
  }
}

// ── View-once tuning ────────────────────────────────────────────────────────

/** Burn an armed message's media this long after it was sent, opened or not. */
const VIEW_ONCE_DEADLINE_MS = 14 * 24 * 60 * 60 * 1000;

/**
 * How long a download ticket stays valid. This is also the retry window: a
 * client whose fetch dies on bad cellular asks `openViewOnce` again and gets
 * the SAME nonce back, because re-minting would be indistinguishable from a
 * second view. Long enough for a multi-megabyte photo on a bad connection.
 */
const VIEW_ONCE_NONCE_TTL_MS = 120_000;

/**
 * Delay between "the last recipient opened it" and deleting the blob. Must
 * exceed the nonce TTL, or we would delete the file out from under the very
 * download that triggered the burn.
 */
const VIEW_ONCE_BURN_GRACE_MS = VIEW_ONCE_NONCE_TTL_MS + 30_000;

// ── Live-location tuning ────────────────────────────────────────────────────

/**
 * The durations a live share may be started for, in milliseconds.
 *
 * A closed set rather than a free number, and validated server-side rather
 * than only offered client-side: `liveExpiresAt` is the entire safety property
 * of this feature, so "how long am I visible for" must not be something a
 * client can set to a year by sending a bigger integer.
 *
 * 15 min / 1 h / 8 h is the set the large messengers converged on, and the
 * reasoning behind it is sound — meeting someone now, an outing, a day out —
 * so it is copied rather than re-derived. Mirrored client-side in
 * `LiveShareDuration` (lib/models/location_share.dart); keep the two in step.
 */
const LIVE_SHARE_DURATIONS_MS = [
  15 * 60 * 1000,
  60 * 60 * 1000,
  8 * 60 * 60 * 1000,
];

/**
 * Smallest gap between two accepted position updates on one share.
 *
 * A rate limit rather than a smoothing filter. The client already throttles to
 * one publish per 10 s (`LiveLocationPublisher`), so in normal operation this
 * never fires; it exists because `updateLiveLocation` is a public mutation and
 * a client in a retry loop — or one that simply has a bug — must not be able
 * to rewrite one row hundreds of times a second on the box crons.ts:6-13
 * describes. Deliberately below the client's own interval so clock skew
 * between the two cannot silently drop legitimate updates.
 */
const LIVE_UPDATE_MIN_INTERVAL_MS = 5_000;

/**
 * Row budget for the "starting a share ends your previous one" scan in `send`,
 * and for the repair sweep. Both range over the currently-live bucket, whose
 * size is the number of shares running across the whole deployment right now —
 * a set measured in tens. The cap is a guarantee about the read set rather
 * than a claim about the data: nothing breaks if it is hit, because every
 * share also carries its own `runAt`.
 */
const LIVE_SHARE_SUPERSEDE_SCAN_LIMIT = 100;

/**
 * Strips a view-once message down to what a client is allowed to hold.
 *
 * This is the whole feature. `files:getFileUrl` is a public query, and on a
 * self-hosted deployment `ctx.storage.getUrl` returns an unsigned URL with no
 * expiry (see the comment in lib/media/file_url_cache.dart). So the storage id
 * IS the picture: any client that learns one can fetch the bytes forever,
 * without ever calling `openViewOnce`. Every read path therefore has to remove
 * it — and remove it unconditionally, including for the sender, so no branch
 * can leak it by being forgotten.
 *
 * `viewOnceOpened` costs one indexed lookup, and only for armed messages, so
 * ordinary rooms pay nothing. Scoping it to the viewer's OWN ledger rows is
 * also what keeps this safe in a subscribed query: inserting a row refires
 * that viewer's `list` (which is how opening on web greys the bubble out on
 * their phone) and nobody else's.
 */
export async function sanitizeViewOnce(ctx: any, msg: any, viewerUserId: any) {
  if (msg?.viewOnce !== true) return msg;
  // `posterStorageId` is stripped in depth, not as the guard. `send` never
  // writes one on an armed message (it deletes the blob instead) except a
  // video note's micro poster: a blurred frame of at most
  // `VIEW_ONCE_POSTER_MAX_BYTES`, which the sealed bubble draws under its dust
  // layer and which reveals nothing. That one is passed through after the
  // same size check `files:getFileUrl` makes before serving it: one storage
  // metadata read, and only for an armed video note that has a poster.
  // `mediaDurationMs` is deliberately NOT stripped: see `viewOnceKeepsDuration`.
  const {
    mediaStorageId: _id,
    mediaWidth: _w,
    mediaHeight: _h,
    posterStorageId: poster,
    ...rest
  } = msg;
  const keptPoster =
    msg.type === "videoNote" && (await isMicroPoster(ctx, poster))
      ? { posterStorageId: poster }
      : {};
  let opened = false;
  if (viewerUserId) {
    const row = await ctx.db
      .query("viewOnceViews")
      .withIndex("by_message_user", (q: any) =>
        q.eq("messageId", msg._id).eq("userId", viewerUserId)
      )
      .first();
    opened = row !== null;
  }
  return { ...rest, ...keptPoster, viewOnceOpened: opened };
}

/**
 * The reactions on one message, for the transcript queries.
 *
 * Reads `reactions.by_message` only when `msg.hasReactions` is `true`. Any
 * other row costs nothing — and "nobody reacted" is the common case by a wide
 * margin, which is the whole point: `list` is re-run for every viewer of a
 * room on every message sent into it, and it used to spend a hundred index
 * reads per run finding nothing. See the field comment in schema.ts.
 *
 * Reactivity is preserved, not bypassed: `addReaction` patches the message
 * row it reacts to, and every caller here holds that row in its read set, so
 * the first reaction on a message re-fires the query and the read happens.
 */
export async function reactionsFor(
  ctx: any,
  msg: any
): Promise<Doc<"reactions">[]> {
  if (msg.hasReactions !== true) return [];
  return await ctx.db
    .query("reactions")
    .withIndex("by_message", (q: any) => q.eq("messageId", msg._id))
    .collect();
}

// ── Shared-content indexing ─────────────────────────────────────────────────

/**
 * URL detection, for `messages.hasLink`.
 *
 * This is a deliberate port of `UrlDetector._pattern` in
 * lib/services/link_preview_service.dart, and the two must stay identical:
 * the LINKS tab decides *which rows to read* from this one and then decides
 * *what to render* with the Dart one, so a disagreement shows up as a page of
 * results that renders empty rather than as an error.
 * `url_detector_parity_test.dart` reads both literals and compares them.
 *
 * Only ever asked a yes/no question, so the client's extra trailing-punctuation
 * trim is irrelevant here — it can only shorten a match, never remove one.
 * The `i` flag is not decoration: the Dart side is `caseSensitive: false`, and
 * without it a message reading `HTTP://EXAMPLE.COM` would be linkified in its
 * bubble and yet never appear in the LINKS tab, because this is what decides
 * whether the row is in the index at all.
 */
export const LINK_PATTERN = /https?:\/\/[^\s<>"]+/i;

/**
 * Which shared-content tab a message belongs in, or undefined for none.
 *
 * The `hasBlob` argument is load-bearing and easy to mistake for a formality:
 * `messages:send` accepts `type: "image"` with no `mediaStorageId`, and
 * `ChatRepository` posts exactly that when its retained-bytes cap refuses an
 * upload. Bucketing one puts a tile in the grid that can never load and can
 * never be dismissed.
 *
 * Armed messages get no bucket at all, which is what keeps a view-once photo
 * out of the browser structurally — `eq()` cannot match an absent field — as
 * opposed to by a filter somebody has to remember to write on every read path.
 */
export function galleryBucketFor(
  type: string,
  hasBlob: boolean,
  viewOnce: boolean
): string | undefined {
  if (!hasBlob || viewOnce) return undefined;
  switch (type) {
    case "image":
    case "video":
    // A circular video note is a video for browsing purposes. It gets no tab of
    // its own: one note in a room is a message, and a MEDIA tab that split them
    // out would be a tab that is empty for almost everybody.
    case "videoNote":
      return "media";
    case "audio":
      return "voice";
    case "file":
      return "file";
    default:
      return undefined;
  }
}

export const LINK_PREVIEW_CAPS = { url: 2048, title: 300, description: 500, siteName: 100 } as const;

/**
 * The stored form of a sender-built link preview, or undefined when it may not
 * be kept. Only a plain `text` message qualifies, and only when its text
 * contains the previewed url verbatim.
 */
export function cleanLinkPreview(
  msgType: string,
  armed: boolean,
  content: string,
  preview:
    | { url: string; title?: string; description?: string; siteName?: string }
    | undefined
) {
  if (!preview || armed || msgType !== "text") return undefined;
  const url = preview.url.trim();
  if (url.length === 0 || url.length > LINK_PREVIEW_CAPS.url) return undefined;
  if (!/^https?:\/\//i.test(url) || !(content ?? "").includes(url)) return undefined;
  const clip = (s: string | undefined, n: number) => {
    const t = s?.trim();
    return t ? t.slice(0, n) : undefined;
  };
  const title = clip(preview.title, LINK_PREVIEW_CAPS.title);
  const description = clip(preview.description, LINK_PREVIEW_CAPS.description);
  const siteName = clip(preview.siteName, LINK_PREVIEW_CAPS.siteName);
  return {
    url,
    ...(title !== undefined ? { title } : {}),
    ...(description !== undefined ? { description } : {}),
    ...(siteName !== undefined ? { siteName } : {}),
  };
}

/**
 * Whether [url] is one of KLIPY's, and so allowed on a GIF or sticker row.
 *
 * The whole reason `mediaUrl` can exist safely. Every client loads that URL
 * the moment the message scrolls into view, so without this check a sender
 * could put any address they liked in front of every member of a room — a
 * tracking pixel that logs who read the message and from where. Restricting it
 * to KLIPY's published network allowlist (`klipy.com` and its subdomains)
 * means the only party that learns anything is the one the viewer's own app
 * already talks to while browsing GIFs.
 *
 * HTTPS only, and capped in length because it is copied into reply previews
 * and forwards.
 */
export function isKlipyUrl(url: unknown): url is string {
  if (typeof url !== "string" || url.length === 0 || url.length > 2048) {
    return false;
  }
  try {
    const u = new URL(url);
    return (
      u.protocol === "https:" &&
      (u.hostname === "klipy.com" || u.hostname.endsWith(".klipy.com"))
    );
  } catch (_) {
    return false;
  }
}

/**
 * The GIF/sticker fields a send is allowed to write, or null to downgrade it.
 *
 * The client only ever NAMES the picture: a KLIPY URL, or a sticker id. What
 * lands on the row is decided here — the sticker's blob, format and size come
 * off its own `stickers` row, never from the caller, so nobody can send "a
 * sticker" that is really an arbitrary storage id.
 *
 * `mediaSource` on the result is also a permission: "pack" (an official pack)
 * is text-shaped for the child guard, while "klipy" and "personal" (a photo
 * somebody cut out) are pictures and need the media grant. See
 * [permissionsFor].
 *
 * Null rather than a throw for the reason the location block in `sendCore`
 * gives: a refused send strands a retry-forever bubble that no retry can fix.
 * The message goes out as text instead, which still says something.
 */
export async function expressionFieldsFor(
  ctx: any,
  type: string,
  a: {
    mediaSource?: string;
    mediaUrl?: string;
    mediaPreviewUrl?: string;
    mediaRef?: string;
    stickerId?: any;
    mediaWidth?: number;
    mediaHeight?: number;
  }
): Promise<Record<string, any> | null> {
  const size = (n: unknown) =>
    typeof n === "number" && Number.isFinite(n) && n > 0 && n < 10_000
      ? Math.round(n)
      : undefined;
  const klipy = () => {
    if (a.mediaSource !== "klipy" || !isKlipyUrl(a.mediaUrl)) return null;
    return {
      mediaSource: "klipy",
      mediaUrl: a.mediaUrl,
      // Dropped rather than refusing the send: it is only a thumbnail.
      mediaPreviewUrl: isKlipyUrl(a.mediaPreviewUrl) ? a.mediaPreviewUrl : undefined,
      mediaRef:
        typeof a.mediaRef === "string" && a.mediaRef.length <= 200
          ? a.mediaRef
          : undefined,
      mediaWidth: size(a.mediaWidth),
      mediaHeight: size(a.mediaHeight),
    };
  };

  if (type === "gif") return klipy();
  if (type !== "sticker") return null;

  if (a.stickerId === undefined) {
    const k = klipy();
    return k ? { ...k, stickerFormat: "image" } : null;
  }
  const sticker = await ctx.db.get(a.stickerId);
  if (!sticker || sticker.deletedAt !== undefined) return null;
  const pack = await ctx.db.get(sticker.packId);
  if (!pack) return null;
  return {
    mediaSource: pack.kind === "official" ? "pack" : "personal",
    stickerId: sticker._id,
    stickerStorageId: sticker.storageId,
    stickerFormat: sticker.format,
    mediaWidth: sticker.width,
    mediaHeight: sticker.height,
    // Not a column: `sendCore` takes it as the fallback alt text and strips
    // it before the insert.
    alt: sticker.emoji,
  };
}

/**
 * Which guarded capabilities a write actually uses.
 *
 * Two independent booleans, not one type string, and the difference is a
 * security boundary rather than a refactor. `guardOutgoing` used to branch on
 * the type, which left two holes:
 *
 *  * A mixed forward batch collapses to ONE type string, so a selection of nine
 *    photos and one location was described as "a location" — and a child with
 *    location allowed and media forbidden could forward the photos.
 *  * `send` accepts a `mediaStorageId` on any type at all, so a `location`
 *    message carrying a blob took the location branch and never met the media
 *    gate. The blob is fetchable via `files:getFileUrl` even though nothing
 *    renders it.
 *
 * Keyed on [hasBlob] rather than on the type for exactly that second reason: an
 * attachment is an attachment whatever the message calls itself.
 */
/**
 * The types that need no grant beyond being able to write in the room at all.
 *
 * `text` was the whole set until polls arrived, and adding to it IS a
 * permission change, so it is stated here rather than buried in an expression.
 *
 * The three interactive kinds join it because a poll, a checklist and an event
 * are words — a prompt and some labels the sender typed, carrying no blob and
 * no coordinates. Gating them behind the MEDIA grant would mean a child who may
 * say "pizza or curry?" may not ask it as a poll, which is not a distinction
 * the guardian switch is about: that switch is about pictures and video leaving
 * the device. See `childGuard.ts`.
 *
 * Note what this does NOT relax. `system` stays outside the set, exactly where
 * the pre-existing `!== "text"` put it — extending a text-shaped exemption is
 * not the place to quietly change an unrelated type's posture.
 */
// "game" is an in-chat game's card (`matches.ts`): a name and a live body,
// no blob, so it is as harmless to a child account as a poll.
const TEXT_SHAPED_TYPES = new Set([
  "text",
  "poll",
  "checklist",
  "event",
  "game",
  "gameMove",
  "challenge",
]);

export function permissionsFor(
  type: string,
  hasBlob: boolean,
  mediaSource?: string
) {
  const location = type === "location" || type === "liveLocation";
  // A sticker from one of OUR packs is art the app shipped, as harmless as the
  // emoji it stands for, so it needs no grant beyond writing at all. A KLIPY
  // GIF or sticker, or a personal sticker cut out of somebody's photo, is a
  // picture from outside and falls through to the media gate below.
  // The room posting policy's half of the answer (see `roomPolicy.ts`):
  // WHAT this is, independent of whether a child may send it.
  const kinds: PostKind[] = [postKindOf(type)];
  if (type === "sticker" && mediaSource === "pack" && !hasBlob) {
    return { location: false, media: false, kinds };
  }
  return {
    kinds,
    location,
    // A location message is not media, but a location message with a file
    // attached to it needs both — see above. And an interactive message with a
    // blob somehow attached needs the media grant like anything else would:
    // `hasBlob` leads for the reason it always has, that an attachment is an
    // attachment whatever the message calls itself.
    media: hasBlob || (!location && !TEXT_SHAPED_TYPES.has(type)),
  };
}

/**
 * Everything that must be true before a message may be written into a room,
 * plus the three values that fall out of checking it.
 *
 * Extracted so `send` and `forwardToRoom` cannot disagree about who may write
 * where — the same reasoning as `removeMessageAndFanout` two functions down,
 * and a sharper case, because every check in here is a security check. A
 * forward that grew its own copy of the DM block rule would be a way to reach
 * someone who blocked you.
 *
 * Returns the lazy `roster` rather than a resolved list because `send` needs it
 * again afterwards (view-once recipient counts, mention resolution) and most
 * sends never need it at all.
 *
 * [needs] is only consulted by the child policy: which of the two guarded
 * capabilities this write actually uses. A SET rather than a type string,
 * because the two are independent and a batch can want both — see
 * [permissionsFor] for the argument, and for the two holes the type-string
 * version had.
 */
export async function guardOutgoing(
  ctx: any,
  roomId: any,
  userId: any,
  needs: {
    media: boolean;
    location: boolean;
    // What the room's posting policy is asked to grant. Required, so a new
    // caller cannot forget it and slip past the policy by omission.
    kinds: readonly PostKind[];
    actions?: readonly RoomAction[];
  },
  senderName?: string
) {
  // Membership, the sender and the room, together.
  //
  // These three are mutually independent — no one of them decides whether
  // another is needed — and they used to be three awaits in a row, with the
  // user read happening TWICE (once inside `childPolicyOf`, once for the
  // display name) and the room read after that. Four serial index hits where
  // one round of three does. On a warm backend that is noise; on one whose
  // working set has been paged out it is four disk waits instead of one, and
  // it lands on the ack the sender is watching a clock icon for.
  const [membership, senderUser, room] = await Promise.all([
    ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q: any) =>
        q.eq("roomId", roomId).eq("userId", userId)
      )
      .first(),
    ctx.db.get(userId),
    ctx.db.get(roomId),
  ]);
  if (!membership) throw new Error("NOT_A_MEMBER");

  // The room's posting policy: may a MEMBER put this here at all? Before the
  // child guard so a read-only room answers the same way for everyone, and
  // with the sender row already in hand so a system poster's bypass costs no
  // extra read. See `roomPolicy.ts`.
  await assertRoomAllows(
    ctx,
    room,
    userId,
    { kinds: needs.kinds, actions: needs.actions },
    senderUser
  );

  // The room's roster, fetched at most once and only if something actually
  // needs it. Three separate branches want it — the DM block check, the armed
  // view-once recipient count, and mention resolution — and before this they
  // each ran their own identical `by_room` collect. Lazy so an ordinary text
  // send into a group room still reads nothing extra.
  let rosterCache: any[] | null = null;
  const roster = async () =>
    (rosterCache ??= await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q: any) => q.eq("roomId", roomId))
      .collect());

  // Child guard. Membership alone isn't enough: a grant can be revoked while
  // the child is still sitting in the room, and the room's members can change
  // after approval. Re-checked on every send so revocation is immediate rather
  // than "until they close the screen".
  const policy = childPolicyOfUser(senderUser);
  if (policy !== null) {
    // Hand over the roster and the room we already hold. Without them this
    // ran its own unbounded `roomMembers` collect and its own `rooms` get —
    // so a child sending into a big room paid for the roster twice.
    if (
      !(await childMayUseRoom(ctx, userId, roomId, {
        members: await roster(),
        room,
      }))
    ) {
      throw new Error(ERR_APPROVAL_REQUIRED);
    }
    // Two independent gates, checked independently. They were an if/else-if
    // over a type string and that was wrong twice: a batch containing a photo
    // AND a location was described by whichever branch came first, so one
    // permission let the other through; and a `location`-typed message carrying
    // a blob took the location branch and skipped the media gate entirely.
    // Both disappear once the caller says what it NEEDS instead of what it is.
    //
    // `?? false` on the location flag rather than `?? true`: a child account
    // created before that flag existed has a stored policy object without it,
    // and the safe reading of a missing answer here is no. See
    // LOCATION_POLICY_FLAG in childGuard.ts for why it is a second switch.
    if (needs.location && !(policy[LOCATION_POLICY_FLAG] ?? false)) {
      throw new Error(ERR_NOT_ALLOWED);
    }
    if (needs.media && !policy.mediaEnabled) {
      throw new Error(ERR_NOT_ALLOWED);
    }
  }

  // Typed `string` up front rather than inferred from the optional argument,
  // so callers destructuring this get a name they can pass straight to the
  // push action without re-proving it is present.
  // Read off the document fetched above rather than fetching it again.
  //
  // The account's own name, never the caller's `senderName`: that argument
  // is stored on the message and becomes the push notification's title, so
  // trusting it let anyone send a push "from" MonkeyHub Team, past the
  // reserved-name and language checks every real name goes through. Kept as
  // a fallback only for a sender row that is somehow gone.
  const resolvedSenderName: string =
    senderUser?.name || senderUser?.username || senderName || "Unknown";

  // DM block enforcement.
  //
  // Group rooms allow blocks to be one-way (the blocker hides the blockee
  // client-side). For DMs we hard-stop sends in either direction so the block
  // is absolute. The error is intentionally generic — never reveal to the
  // sender that they're the one being blocked.
  if (room?.name?.startsWith("dm:")) {
    const otherMember = await roster();
    const otherId = otherMember.find(
      (m: any) => m.userId.toString() !== userId.toString()
    )?.userId;
    if (otherId) {
      // Both directions at once. Neither answer gates the other — the pair of
      // throws below is what distinguishes them — so serializing these was two
      // index hits of latency for one hit of information.
      const [iBlockedThem, theyBlockedMe] = await Promise.all([
        ctx.db
          .query("blocks")
          .withIndex("by_pair", (q: any) =>
            q.eq("userId", userId).eq("blockedUserId", otherId)
          )
          .first(),
        ctx.db
          .query("blocks")
          .withIndex("by_pair", (q: any) =>
            q.eq("userId", otherId).eq("blockedUserId", userId)
          )
          .first(),
      ]);
      if (iBlockedThem) throw new Error("UNBLOCK_FIRST");
      if (theyBlockedMe) throw new Error("MESSAGE_FAILED");
    }
  }

  // Chamber of Secrets. Derived from the TARGET room, which is what makes
  // forwarding out of an ephemeral room into a permanent one a laundering
  // path — `forwardToRoom` refuses that at the source instead.
  //
  // Not for a secret room on the "seen" clock: there `messageLifetime` is the
  // grace after everyone has seen a message, enforced by the vanish machinery
  // (`vanishUntil`), with no `expiresAt` and no per-message job.
  const expiresAt =
    room?.messageLifetime && !isSeenClockRoom(room)
      ? Date.now() + room.messageLifetime * 1000
      : undefined;

  return { room, roster, resolvedSenderName, expiresAt, senderUser };
}

/**
 * The room-card line for an armed message: what KIND it is, and nothing else.
 *
 * Never the caption, a duration or a filename, because this string is also the
 * push body and so lands on a lock screen. The words match the ones the
 * moderator transcript uses (`describeMessage` in moderationCore.ts) and the
 * client's own preview line, so a voice note reads as one wherever it is
 * named. `[photo]` rather than `[image]` is the existing wire value for an
 * armed photo and is kept. Anything else that can be armed in principle (no
 * UI arms a document) gets a word that names no content at all.
 */
export function viewOncePreviewFor(type: string): string {
  switch (type) {
    case "image":
      return "[photo]";
    case "video":
      return "[video]";
    case "videoNote":
      return "[video note]";
    case "audio":
      return "[voice message]";
    default:
      return "[media]";
  }
}

/**
 * Whether an armed message of [type] keeps its playing time.
 *
 * A voice message or video note is sealed but not secret about its length:
 * the bubble shows "0:12" before it is opened, as Telegram's does, and the
 * sender's own recorder already showed the same number. Every other armed
 * kind drops it with the rest of its metadata.
 */
export function viewOnceKeepsDuration(type: string): boolean {
  return type === "audio" || type === "videoNote";
}

/**
 * The one line a room card shows for its newest message.
 *
 * Also the push body (`notifications.sendMessagePush` is handed this exact
 * string), which is why the text case runs through `maskSpoilers`: a
 * spoiler is a promise that the words stay hidden until touched, and a
 * lock-screen banner or a chat-list row is the one place the reader never
 * touched anything. Masked HERE rather than in `notifications` so the room
 * card, the push and every repair path agree by construction.
 *
 * Shared by `send` and by the preview repair in `removeMessageAndFanout`,
 * which each spelled it out before — and had already drifted: the repair had
 * no armed-photo case, so deleting the newest message re-labelled a view-once
 * photo as a plain `[image]`. The same `removeMessageAndFanout` reasoning
 * applies, one function up.
 *
 * A document is the one attachment whose preview is not a category. `[file]`
 * would make every document on the room list identical, so the name is used
 * where there is one — it is already the thing the sender chose to say.
 */
export function roomPreviewFor(msg: {
  e2ee?: number;
  type?: string;
  content?: string;
  fileName?: string;
  viewOnce?: boolean;
  formatting?: FormattingSpan[];
  // A vanishing message previews as a neutral line, for the same reason a
  // secret room's does: the chat list is visible on a lock screen.
  vanishUntil?: number;
}): string {
  // An encrypted row has no text the server could preview.
  if (isE2eeRow(msg)) return E2EE_ROOM_PREVIEW;
  if (msg.vanishUntil !== undefined) return VANISH_PREVIEW;
  const type = msg.type ?? "text";
  // Masked BEFORE the slice: span offsets index the whole `content`.
  if (type === "text") {
    return maskSpoilers(msg.content ?? "", msg.formatting).slice(0, 100);
  }
  if (msg.viewOnce === true) return viewOncePreviewFor(type);
  if (type === "file") {
    const name = (msg.fileName ?? "").slice(0, 100);
    return name.length > 0 ? name : "[file]";
  }
  // Spelled out rather than left to the fallback below, which would render
  // the wire name verbatim and put the literal "[liveLocation]" on a room
  // card. Coordinates are deliberately NOT in the preview: a room list is
  // visible on a lock screen, over a shoulder, and in a screenshot of the
  // chats tab, and none of those are places somebody agreed to be located.
  if (type === "location") return "[location]";
  if (type === "liveLocation") return "[live location]";
  // Spelled out rather than falling through to `[videoNote]`, which is a
  // camelCase identifier leaking onto the chat list where every other preview
  // is a word.
  if (type === "videoNote") return "[video note]";
  // The three interactive kinds preview as their own prompt, which is why
  // `interactions:create` puts the question in `content` at all — see the
  // `messageInteractions` schema header. A room card saying "pizza or curry?"
  // is the useful thing; "[poll]" is the label of a thing.
  //
  // Prefixed rather than bare so a chat list still distinguishes a poll from
  // somebody typing the same words, and prefixed with a WORD rather than an
  // emoji because this string is also read by `notifications` (which adds its
  // own glyph) and by screen readers.
  if (
    type === "poll" ||
    type === "checklist" ||
    type === "event" ||
    type === "game" ||
    type === "challenge"
  ) {
    const prompt = (msg.content ?? "").slice(0, 100);
    return prompt.length > 0 ? `[${type}] ${prompt}` : `[${type}]`;
  }
  // A GIF says what it is, not its title — "[GIF] Hello" would read as though
  // the sender had typed "Hello". A sticker's `content` is the emoji it stands
  // for, which is exactly what a room card should show beside the word.
  // A game move reads as the game on the chat list ("[game] Chess · move
  // 12"), so a game's card and its moves share one glyph there.
  if (type === "gameMove") {
    const line = (msg.content ?? "").slice(0, 100);
    return line.length > 0 ? `[game] ${line}` : "[game]";
  }
  if (type === "gif") return "[GIF]";
  if (type === "sticker") {
    // Only an emoji rides along. A pack sticker's `content` is the emoji it
    // stands for; a KLIPY sticker's is its title ("Whatever Nevermind"),
    // which on a room card would read as typed text — and a 16-character cut
    // of it read as a broken one.
    const alt = (msg.content ?? "").trim();
    const isEmoji = alt.length > 0 && alt.length <= 16 && !/[\p{L}\p{N}]/u.test(alt);
    return isEmoji ? `[sticker] ${alt}` : "[sticker]";
  }
  return `[${type}]`;
}

/**
 * Ends a live share: freezes the last position, stamps `liveEndedAt`, and
 * takes the row out of the sweep index.
 *
 * One function for all three ways a share can end — the sharer stopping it,
 * the scheduled expiry firing, and the repair sweep catching one whose
 * schedule was lost — because the three must produce an identical row. A
 * separately-written stop path that forgot to unset `liveShareLive` would
 * leave the message in the sweep bucket forever, re-examined every six hours
 * and never leaving.
 *
 * Idempotent: a row that is already ended has no `liveShareLive`, so the
 * second caller returns without writing. That matters because the scheduled
 * expiry and the sweep genuinely do race on a share the user stopped a second
 * before its deadline.
 *
 * [endedAt] is the moment the share is *recorded* as having stopped. The
 * scheduler passes the deadline rather than "now" so a job that runs three
 * minutes late doesn't claim the share ran three minutes longer than it did.
 *
 * The coordinates are left alone on purpose. Every fix on this row was already
 * delivered to this room while the share was running, so clearing them
 * discloses nothing and costs the transcript its record of where the person
 * was when it ended — which is exactly what a static share would have left.
 */
async function endLiveShare(ctx: any, msg: any, endedAt: number) {
  if (msg?.liveShareLive !== true) return false;
  await ctx.db.patch(msg._id, {
    liveEndedAt: endedAt,
    liveShareLive: undefined,
  });
  return true;
}

/**
 * Resolve @-mentions for a message body. The client sends ids; everything
 * else is decided here, because the client is not in a position to be trusted
 * about who may be pinged.
 *
 * Extracted so `send` and `editMessage` cannot disagree about who may be
 * named — the same reasoning as `guardOutgoing` above. An edit that resolved
 * mentions under looser rules than the send would be a way to ping people the
 * original message was not allowed to.
 *
 * Five guards, each closing something different:
 *
 *  * The cap is applied BEFORE any `ctx.db.get`, so a hostile client can't
 *    buy an unbounded read set (or an unbounded push fan-out) by sending a
 *    huge array. Truncating silently rather than throwing is deliberate —
 *    the client caps too, and a disagreement must never fail a send the
 *    user has already made.
 *  * De-duplication, because the array answers "who", not "how many".
 *  * The sender's own id is dropped: `unreadForRoom` already skips your own
 *    messages, so a self-mention could only ever be dead weight.
 *  * Membership, which IS the authorization model here — without it any
 *    client could ping any account on the deployment.
 *  * The handle must actually appear in `content`. Otherwise "hi" could
 *    notify twenty people, and the text would disagree with the badge.
 */
async function resolveMentions(
  ctx: any,
  content: string,
  userId: any,
  roster: () => Promise<any[]>,
  room: any,
  mentionedUserIds: any[] | undefined,
  mentionsEveryone: boolean | undefined
): Promise<{
  resolvedMentions: Array<{ userId: any; username: string }> | undefined;
  everyone: boolean;
}> {
  const MAX_MENTIONS = 20;
  let resolvedMentions:
    | Array<{ userId: any; username: string }>
    | undefined;
  if (mentionedUserIds && mentionedUserIds.length > 0) {
    const wanted = [
      ...new Set(mentionedUserIds.slice(0, MAX_MENTIONS).map(String)),
    ].filter((id) => id !== userId.toString());
    if (wanted.length > 0) {
      const memberIds = new Set(
        (await roster()).map((m: any) => m.userId.toString())
      );
      const out: Array<{ userId: any; username: string }> = [];
      for (const id of wanted) {
        if (!memberIds.has(id)) continue;
        const u = await ctx.db.get(id as any);
        const handle = (u as any)?.username;
        if (!handle) continue;
        if (!content.includes(`@${handle}`)) continue;
        out.push({ userId: (u as any)._id, username: handle });
      }
      // Never store an empty array — the field is meant to be sparse.
      if (out.length > 0) resolvedMentions = out;
    }
  }
  // `@everyone` is only meaningful where there is a crowd to address, and a
  // DM already has the other person's full attention.
  let everyone =
    mentionsEveryone === true &&
    !room?.name?.startsWith("dm:") &&
    content.includes("@everyone");
  // In a crowd it pings everyone's phone, so past a small group only admins
  // may. Downgraded to a plain message rather than refused: the text still
  // posts, it just doesn't ring the room.
  if (everyone && (room?.memberCount ?? 0) > EVERYONE_OPEN_MAX_MEMBERS) {
    const mine = (await roster()).find(
      (m: any) => m.userId.toString() === userId.toString(),
    );
    everyone = mine?.role === "owner" || mine?.role === "admin";
  }
  return { resolvedMentions, everyone };
}

/** The formatting span types a message may carry. A closed set validated
 * server-side: an unrecognized type is dropped rather than stored, so a
 * hostile or future client cannot park arbitrary strings on a row every
 * member subscribes to. Must match `FormattingType` in the Dart model. */
const FORMATTING_TYPES = new Set([
  "bold",
  "italic",
  "strikethrough",
  "underline",
  "spoiler",
  "link",
  "code",
]);

/** Most formatting spans one message may carry. A guarantee about the row's
 * size (the row is re-sent to every member on every reaction change), not an
 * expectation about real use — the composer can't produce anywhere near this
 * many. Truncating silently rather than throwing, for the same reason the
 * mention cap does: the client caps too, and a disagreement must never fail
 * a send the user has already made. */
const MAX_FORMATTING_ENTITIES = 50;

/** One stored formatting span — the `messages.formatting` element shape. */
export type FormattingSpan = {
  start: number;
  end: number;
  type: string;
  url?: string;
};

/**
 * What stands in for spoiler text anywhere the reader has not touched it —
 * the push body, the room card, a reply quote.
 *
 * A fixed run rather than one block per character: the length of a spoiler
 * is part of what it hides ("▒▒▒" next to a question about a name is an
 * answer). Five is wide enough to read as a redaction at a glance, and the
 * glyph is the same one Telegram's chat list uses, so nobody has to learn it.
 * Not a word like "Spoiler": every other placeholder this string sits beside
 * is language-neutral because the backend has no locale to speak in.
 */
export const SPOILER_MASK = "▒▒▒▒▒";

/**
 * `content` with every spoiler span replaced by [SPOILER_MASK].
 *
 * Overlapping and touching spoiler spans collapse into one mask — the
 * composer can produce them (toggle, retype, toggle) and two masks side by
 * side would describe a boundary the sender never drew. Offsets are the
 * stored UTF-16 code units, which is exactly what `slice` takes, so this is
 * safe to run on the raw row; anything malformed is clamped rather than
 * thrown on, because a preview must never fail a send.
 */
export function maskSpoilers(
  content: string,
  formatting?: FormattingSpan[] | null
): string {
  if (!formatting || formatting.length === 0) return content;
  const spans = formatting
    .filter((f) => f.type === "spoiler")
    .map((f) => ({
      start: Math.max(0, Math.min(content.length, Math.floor(f.start))),
      end: Math.max(0, Math.min(content.length, Math.floor(f.end))),
    }))
    .filter((f) => f.start < f.end)
    .sort((a, b) => a.start - b.start);
  if (spans.length === 0) return content;
  let out = "";
  let cursor = 0;
  let open: { start: number; end: number } | null = null;
  const flush = () => {
    if (!open) return;
    out += content.slice(cursor, open.start) + SPOILER_MASK;
    cursor = open.end;
    open = null;
  };
  for (const s of spans) {
    if (open && s.start <= open.end) {
      open.end = Math.max(open.end, s.end);
      continue;
    }
    flush();
    open = { start: s.start, end: s.end };
  }
  flush();
  return out + content.slice(cursor);
}

/**
 * Validate client-supplied formatting spans against the content they claim
 * to describe. Returns `undefined` when nothing survives — the field is
 * sparse, never `[]`.
 *
 * Every span must lie inside the string (`0 <= start < end <= length`,
 * integers only — a fractional or out-of-range offset would make clients
 * substring past the end of the text) and a link span must carry a URL the
 * same `LINK_PATTERN` the linkifier trusts would accept. Overlaps are NOT
 * rejected: bold-inside-italic is legitimate nesting and the renderer folds
 * styles per character range.
 */
function sanitizeFormatting(
  content: string,
  raw?: Array<{ start: number; end: number; type: string; url?: string }>
): Array<{ start: number; end: number; type: string; url?: string }> | undefined {
  if (!raw || raw.length === 0) return undefined;
  const out = raw
    .filter((f) => FORMATTING_TYPES.has(f.type))
    .filter(
      (f) =>
        Number.isInteger(f.start) &&
        Number.isInteger(f.end) &&
        f.start >= 0 &&
        f.start < f.end &&
        f.end <= content.length
    )
    .filter(
      (f) =>
        f.type !== "link" ||
        (typeof f.url === "string" && LINK_PATTERN.test(f.url))
    )
    .slice(0, MAX_FORMATTING_ENTITIES)
    .map((f) => ({
      start: f.start,
      end: f.end,
      type: f.type,
      ...(f.type === "link" ? { url: f.url } : {}),
    }));
  return out.length > 0 ? out : undefined;
}

/** The wire shape of one formatting span, shared by `send` and `editMessage`
 * so the two cannot drift. */
const formattingArg = v.optional(
  v.array(
    v.object({
      start: v.number(),
      end: v.number(),
      type: v.string(),
      url: v.optional(v.string()),
    })
  )
);

/**
 * Everything `messages:send` does, as a plain function.
 *
 * Split out so `scheduledMessages:release` can post a staged message through
 * the exact same path a hand-typed one takes — the membership and child-guard
 * checks, the reply-preview snapshot, mention resolution, the Chamber-of-
 * Secrets `expiresAt` schedule, the `rooms.lastMessage` patch and the push.
 *
 * A shared core rather than a second implementation, following the precedent
 * this file already sets three times over: `guardOutgoing` (shared with
 * `forwardToRoom`), `roomPreviewFor` (see its header — it exists precisely
 * because two copies of the preview logic had already drifted) and
 * `endLiveShare`. A scheduled send that re-derived any of this would be a
 * second place for the child guard to be forgotten, which is the one kind of
 * drift this file cannot afford.
 *
 * `ctx` is a mutation context in both cases, so nothing here changes: the
 * insert, the three `scheduler` calls and the room patch all run in the same
 * transaction as the caller.
 */
// ── Objectionable-text filter ───────────────────────────────────────────────

/** Members whose accounts are read to answer "is a child in here". */
const CHILD_SCAN_LIMIT = 500;

/**
 * The filter, applied to one piece of outgoing chat text. Returns the text to
 * store (masked when needed) or throws `moderationCore.FilterBlockedError`.
 *
 * Cost on the common path is the scan alone: [hasHit] is a fold and three
 * precompiled regexes, no reads. Only a HIT pays for the audience question —
 * is the sender a child (already in hand), or is anyone else in the room one
 * (the lazily fetched roster, then one `get` per member) — and a hit is rare.
 *
 * Skipped in system rooms (the moderation room quotes what it is about, and
 * must not mask its own evidence) and for system senders. A filter hit worth
 * a moderator's attention is filed BEFORE any throw, so a caller that catches
 * the refusal keeps the card: `send` and the scheduled-release path both do.
 */
export async function screenOutgoingText(
  ctx: any,
  args: {
    text: string;
    room: any;
    roster: () => Promise<any[]>;
    senderUser: any;
    roomId: any;
    surface: string;
  },
): Promise<string> {
  const { text, room, senderUser } = args;
  if (!text || isSystemRoom(room) || isSystemAccount(senderUser)) return text;
  if (!hasHit(text)) return text;

  let childInvolved = senderUser?.accountType === ACCOUNT_CHILD;
  if (!childInvolved) {
    const members = (await args.roster()).slice(0, CHILD_SCAN_LIMIT);
    for (const m of members) {
      if (m.userId.toString() === senderUser?._id?.toString()) continue;
      const u = await ctx.db.get(m.userId);
      if (u?.accountType === ACCOUNT_CHILD) {
        childInvolved = true;
        break;
      }
    }
  }
  return await screenAndReport(ctx, {
    text,
    authorId: senderUser._id,
    childInvolved,
    surface: args.surface,
    roomId: args.roomId,
  });
}

export const send = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    content: v.string(),
    type: v.optional(v.string()),          // "text" | "image" | "video" | "videoNote" | "audio" | "url" | "system"
    mediaStorageId: v.optional(v.id("_storage")),
    // Pixel size of the attachment, so a receiver can lay the bubble out at the
    // picture's real ratio before decoding it. See the schema comment.
    mediaWidth: v.optional(v.number()),
    mediaHeight: v.optional(v.number()),
    // Documents. Convex storage keeps no name, type or extension for a blob,
    // so these are the only record of what the attachment actually is. See the
    // schema comment.
    fileName: v.optional(v.string()),
    fileSize: v.optional(v.number()),
    mimeType: v.optional(v.string()),
    // Playing time of an audio or video attachment, when the sender measured
    // it, so a shared-content row can show a duration without decoding. Kept
    // on an armed voice message or video note, dropped on any other armed
    // send; see `viewOnceKeepsDuration`.
    mediaDurationMs: v.optional(v.number()),
    // A poster frame for a video, uploaded as a second blob. On an armed send
    // only a video note's micro poster (<= VIEW_ONCE_POSTER_MAX_BYTES) is
    // kept; anything else is deleted, not stored. See the schema comment.
    posterStorageId: v.optional(v.id("_storage")),
    // Sender-built link preview on a text message; its image is
    // `posterStorageId`. Capped and checked against `content` in `sendCore`.
    linkPreview: v.optional(
      v.object({
        url: v.string(),
        title: v.optional(v.string()),
        description: v.optional(v.string()),
        siteName: v.optional(v.string()),
      })
    ),
    senderName: v.optional(v.string()),
    replyToId: v.optional(v.id("messages")),
    // Burn-after-reading. Armed by the sender in the pre-send editor; see the
    // schema comment on `messages.viewOnce`.
    viewOnce: v.optional(v.boolean()),
    // Sent "as a spoiler": recipients see the picture blurred until they tap.
    // Kept only on an `image` or `video` with a blob; see the schema comment
    // on `messages.mediaSpoiler`.
    mediaSpoiler: v.optional(v.boolean()),
    // Idempotency key. Optional so older clients keep working — they just get
    // the old at-least-once behaviour. See the schema comment on
    // `messages.clientId`.
    clientId: v.optional(v.string()),
    // @-mentions. The client says WHO it meant; this mutation decides what they
    // are called and whether they may be named at all. See `resolveMentions`.
    mentionedUserIds: v.optional(v.array(v.id("users"))),
    mentionsEveryone: v.optional(v.boolean()),
    // Location, on `type: "location"` and `type: "liveLocation"`. Range-checked
    // below rather than trusted: a NaN or a longitude of 4000 would render as a
    // bubble pointing at nowhere that nobody could delete except its sender.
    latitude: v.optional(v.number()),
    longitude: v.optional(v.number()),
    locationAccuracyM: v.optional(v.number()),
    // How long a live share should run for, in milliseconds. Only consulted on
    // `type: "liveLocation"`, and only accepted if it is one of
    // `LIVE_SHARE_DURATIONS_MS` — see the note there on why this is a closed
    // set validated here and not just a client-side picker.
    liveDurationMs: v.optional(v.number()),
    // Rich-text spans over `content`. Validated by `sanitizeFormatting` —
    // the client says where the runs are, this mutation decides whether they
    // fit the text at all.
    formatting: formattingArg,
    // GIFs and stickers, on `type: "gif"` and `type: "sticker"`. The caller
    // names the picture; `expressionFieldsFor` decides what is written. See
    // the schema comment on `messages.mediaSource`.
    mediaSource: v.optional(v.string()),
    mediaUrl: v.optional(v.string()),
    mediaPreviewUrl: v.optional(v.string()),
    mediaRef: v.optional(v.string()),
    stickerId: v.optional(v.id("stickers")),
    // The album this photo or video was sent in (see `messages.albumId`).
    albumId: v.optional(v.string()),
    // With `replyToId` naming an album's first message: the reply is to the
    // whole album, and its preview carries the count.
    replyToAlbum: v.optional(v.boolean()),
    // The sender's own count of that album, used only for an album from
    // before `albumId` existed, which the server has no way to count.
    replyAlbumCount: v.optional(v.number()),
    // Whisper: the people (besides the sender) who may see this message. Absent
    // = an ordinary message. See whisperCore.ts and docs/design/whispers.html.
    whisperTo: v.optional(v.array(v.id("users"))),
  },
  // A filter refusal is RETURNED as the code string rather than thrown. A
  // throw would roll back the whole mutation, and with it the "Filter hit"
  // card `screenOutgoingText` filed for a moderator — which is the one thing
  // a slur aimed at a child must never lose. Current clients read this value
  // and treat it exactly like a thrown guard refusal (`ChatRepository.
  // _postMessage`); a build older than the filter shows the bubble as sent
  // and never sees it echoed, which is the accepted cost for testers.
  handler: async (ctx, args) => {
    // A retry of a send that already landed (the answer was lost on a bad
    // link, the client sent again with the same clientId) is answered with
    // the original row BEFORE the rate limit and the upload claim: it is not
    // a new send, and charging it as one refused retries on exactly the
    // flaky networks that make them. `sendCore` keeps its own check.
    if (args.clientId !== undefined) {
      const existing = await ctx.db
        .query("messages")
        .withIndex("by_room_user_client", (q: any) =>
          q
            .eq("roomId", args.roomId)
            .eq("userId", args.userId)
            .eq("clientId", args.clientId)
        )
        .first();
      if (existing) return existing._id;
    }
    await throttleSend(ctx, args.userId, 1);
    // Media in a room nobody else is in counts against the private budget.
    const room = await ctx.db.get(args.roomId);
    const solo = (room?.memberCount ?? 0) <= 1;
    await claimUpload(ctx, args.mediaStorageId, args.userId, "media", { solo });
    // A poster sent with an armed message is deleted, not kept, unless it is
    // a video note's micro poster (`isMicroPoster`: at most
    // `VIEW_ONCE_POSTER_MAX_BYTES` by storage metadata). Anything bigger is a
    // still of the sender's face, and a blob that is claimed but pointed at by
    // nothing would sit fetchable by id until the orphan sweep. The same-id
    // check stops a poster that names the media itself from deleting the
    // very file this send is about to attach.
    let posterStorageId = args.posterStorageId;
    if (
      args.viewOnce === true &&
      args.mediaStorageId !== undefined &&
      posterStorageId !== undefined &&
      !(args.type === "videoNote" && (await isMicroPoster(ctx, posterStorageId)))
    ) {
      if (posterStorageId.toString() !== args.mediaStorageId.toString()) {
        await discardUpload(ctx, posterStorageId, args.userId);
      }
      posterStorageId = undefined;
    }
    await claimUpload(ctx, posterStorageId, args.userId, "media", { solo });
    // Sending is the plainest proof of which device is in use: its siblings'
    // notifications go quiet for a while. See engagement.ts.
    await noteEngaged(ctx, args.userId);
    try {
      return await sendCore(ctx, { ...args, posterStorageId });
    } catch (err) {
      if (err instanceof FilterBlockedError) return ERR_FILTER_BLOCKED;
      throw err;
    }
  },
});

/**
 * Everything `send` does, as a plain function.
 *
 * Split out so `scheduledMessages:release` can post a staged message down the
 * exact path a hand-typed one takes: the membership and child-guard checks,
 * the DM-block check, the reply-preview snapshot, mention resolution and
 * formatting sanitation, the Chamber-of-Secrets `expiresAt` schedule, the
 * `rooms.lastMessage` patch and the push fan-out.
 *
 * A shared core rather than a second implementation, following the precedent
 * this file already sets three times: `guardOutgoing` (shared with
 * `forwardToRoom`), `roomPreviewFor` — read its header, it exists precisely
 * because two copies of the preview logic had already drifted — and
 * `endLiveShare`. A scheduled send that re-derived any of this would be a
 * second place for the child guard to be forgotten, and the guard is the one
 * thing in here that must never be forgotten twice.
 *
 * `ctx` is a mutation context either way, so nothing about the body changes:
 * the insert, the `scheduler` calls and the room patch all commit in the same
 * transaction as whoever called this.
 */
export async function sendCore(ctx: any, { roomId, userId, content, type, mediaStorageId, mediaWidth, mediaHeight, fileName, fileSize, mimeType, mediaDurationMs, posterStorageId, linkPreview, senderName, replyToId, viewOnce, mediaSpoiler, clientId, mentionedUserIds, mentionsEveryone, latitude, longitude, locationAccuracyM, liveDurationMs, formatting, mediaSource, mediaUrl, mediaPreviewUrl, mediaRef, stickerId, albumId, replyToAlbum, replyAlbumCount, gameMove, quiet, fileMode, whisperTo }: any) {
  if (typeof content === "string" && content.length > MAX_CONTENT_CHARS) {
    throw new Error(ERR_TOO_LONG);
  }
  if (typeof fileName === "string" && fileName.length > 255) {
    fileName = fileName.slice(0, 255);
  }
  // Idempotency, checked before anything else has a chance to happen twice.
  //
  // Everything below this line has side effects that must not be repeated:
  // a second row, a second `rooms.lastMessage` bump, a second push, a second
  // pair of view-once burn schedules. Returning the original id makes a retry
  // indistinguishable from the send having succeeded the first time, which is
  // exactly what the caller believes when it retries.
  if (clientId !== undefined) {
    const existing = await ctx.db
      .query("messages")
      .withIndex("by_room_user_client", (q: any) =>
        q.eq("roomId", roomId).eq("userId", userId).eq("clientId", clientId)
      )
      .first();
    if (existing) return existing._id;
  }

  // `let`, because the location block below downgrades a malformed
  // `location`/`liveLocation` send rather than refusing it. Everything that
  // reads this after that point — the insert, the gallery bucket, the room
  // preview, the push body — must see the type actually written.
  let msgType = type ?? "text";
  // A staff notice is drawn as an official line, so nobody may send one.
  if (
    msgType === "system" &&
    typeof content === "string" &&
    content.startsWith(MOD_NOTICE_PREFIX)
  ) {
    throw new Error("SYSTEM_NOTICE_RESERVED");
  }

  // GIFs and stickers, resolved BEFORE the guard because what they resolve to
  // is part of what the guard checks — an official pack sticker needs no media
  // grant, a KLIPY GIF does. A GIF or sticker never carries an uploaded blob
  // of its own, so `mediaStorageId` is dropped outright rather than trusted;
  // that also keeps these rows out of the gallery and away from every
  // view-once path below. One that does not resolve goes out as text.
  let expressionFields: Record<string, any> = {};
  if (msgType === "gif" || msgType === "sticker") {
    const resolved = await expressionFieldsFor(ctx, msgType, {
      mediaSource,
      mediaUrl,
      mediaPreviewUrl,
      mediaRef,
      stickerId,
      mediaWidth,
      mediaHeight,
    });
    mediaStorageId = undefined;
    posterStorageId = undefined;
    if (resolved) {
      const { alt, ...fields } = resolved;
      expressionFields = fields;
      mediaWidth = resolved.mediaWidth;
      mediaHeight = resolved.mediaHeight;
      // `content` is the alt text: the GIF's title, or the emoji a sticker
      // stands for. It is also what an app too old to know these types shows
      // instead, so it is never left empty.
      content = (content ?? "").trim().slice(0, 200);
      if (content.length === 0) {
        content = alt ?? (msgType === "gif" ? "GIF" : "🙂");
      }
      formatting = undefined;
    } else {
      msgType = "text";
    }
  }

  // Membership, the child guard, DM blocks, the sender's display name and the
  // room's message lifetime — all of it, in the order it has always run. See
  // `guardOutgoing`, which `forwardToRoom` shares so the two cannot disagree
  // about who may write where.
  const { room, roster, resolvedSenderName, expiresAt, senderUser } =
    await guardOutgoing(
      ctx,
      roomId,
      userId,
      {
        // `mediaStorageId !== undefined` and not the type: a blob attached to
        // a `location`-typed send is still an attachment, and used to skip the
        // media gate by taking the location branch. See `permissionsFor`.
        ...permissionsFor(
          msgType,
          mediaStorageId !== undefined,
          expressionFields.mediaSource
        ),
        // A reply is its own grant in the posting policy: a room can take
        // words without taking threads.
        actions: replyToId ? ["reply"] : [],
      },
      senderName
    );
  const guardedKind = postKindOf(msgType);

  // Whispers (docs/design/whispers.html 6.2). The reply parent is read once,
  // here, for both the guard and the quote below. A parent the sender cannot
  // see is treated as missing: nothing of a whisper is ever copied to someone
  // outside it.
  const parentRow = replyToId ? await ctx.db.get(replyToId) : null;
  const replyParent =
    parentRow &&
    parentRow.roomId.toString() === roomId.toString() &&
    canSeeMessage(userId, parentRow, ctx)
      ? parentRow
      : null;
  // An old or buggy client replying to a whisper with no list would quote it in public.
  assertReplyStaysInside(replyParent, whisperTo);
  const whisperList: any[] | undefined =
    whisperTo === undefined || whisperTo === null
      ? undefined
      : await guardWhisper(ctx, {
          room,
          roomId,
          userId,
          whisperTo,
          parent: replyParent,
          mentionsEveryone,
          msgType,
        });

  // An end-to-end encrypted room takes no plaintext from a person. Before the
  // filter below, which may file a moderator card: a refused write leaves no
  // trace. See ERR_E2EE_PLAINTEXT.
  if (room?.e2ee === 1 && !E2EE_PLAINTEXT_TYPES.has(msgType)) {
    throw new Error(ERR_E2EE_PLAINTEXT);
  }

  // The objectionable-text filter: masks, refuses, or files a moderator card.
  // After the guard (so a message that could never be sent is never scanned)
  // and before anything is written. Game moves are machine text.
  if (msgType !== "gameMove") {
    content = await screenOutgoingText(ctx, {
      text: content,
      room,
      roster,
      senderUser,
      roomId,
      surface: "message",
    });
  }

  // Build a denormalized snapshot of the parent at send time. Survives the
  // parent's later deletion so the inline reply tether keeps rendering. We
  // intentionally drop both replyToId AND replyToPreview together if the
  // parent isn't reachable from the same room — never store a dangling id.
  let replyToPreview: {
    senderId: any;
    contentPreview: string;
    type: string;
    mediaStorageId?: any;
    mediaUrl?: string;
    stickerStorageId?: any;
    stickerFormat?: string;
    albumCount?: number;
    mediaSpoiler?: boolean;
  } | undefined;
  let resolvedReplyToId: any | undefined;
  // Thread root, derived from the *resolved* parent. Computing it from the
  // raw `replyToId` arg would let a cross-room parent produce a message
  // that belongs to a thread but has no tether — it'd render in the thread
  // with nothing above it. Written only alongside replyToId/replyToPreview.
  let resolvedRootId: any | undefined;
  if (replyToId) {
    const parent = replyParent;
    if (parent && parent.roomId.toString() === roomId.toString()) {
      const parentContent = plainContentOf(parent);
      // Quoting a view-once photo must not re-publish it. The preview is a
      // permanent, un-burnable copy of the parent, so carrying the parent's
      // `mediaStorageId` here would hand every reader the storage id the
      // read path works so hard to withhold — and would keep the blob
      // looking referenced to `files.gcOrphanedFiles` after the burn.
      // Sentinel mirrors the "__DELETED__" one used by the fanout below.
      const parentIsViewOnce = parent.viewOnce === true;
      replyToPreview = {
        senderId: parent.userId,
        // Spoilers masked: the quote is a permanent copy shown above the
        // reply, untouched and un-revealable, so the hidden words would
        // otherwise sit in the open on every reply to them.
        contentPreview: parentIsViewOnce
          ? "__VIEW_ONCE__"
          : maskSpoilers(parentContent, parent.formatting).slice(0, 140),
        type: parent.type ?? "text",
        // A video's thumbnail is its poster: the video blob itself is not a
        // picture, and every quote of a video showed a broken image.
        mediaStorageId: parentIsViewOnce
          ? undefined
          : parent.type === "video"
            ? parent.posterStorageId
            : parent.mediaStorageId,
        // A quoted GIF or sticker has no `mediaStorageId`, so it brings its own
        // thumbnail: KLIPY's small rendition, or the pack sticker itself.
        mediaUrl: parent.mediaPreviewUrl ?? parent.mediaUrl,
        stickerStorageId: parent.stickerStorageId,
        stickerFormat: parent.stickerFormat,
        // A quote of a spoiler photo is a thumbnail of it, so it is drawn
        // under the same blur. Copied as `true` or not at all.
        ...(parent.mediaSpoiler === true ? { mediaSpoiler: true } : {}),
      };
      // A reply to the whole album: counted here, once, so the tether can
      // say "4 items" forever after, however the album later changes.
      if (replyToAlbum === true && typeof parent.albumId === "string") {
        const members = (
          await ctx.db
            .query("messages")
            .withIndex("by_room_album", (q: any) =>
              q.eq("roomId", roomId).eq("albumId", parent.albumId)
            )
            .take(101)
        ).filter((m: any) => canSeeMessage(userId, m, ctx));
        // An album is a handful of items; the cap only guards a corrupt id.
        const count = Math.min(members.length, 100);
        if (count > 1) replyToPreview.albumCount = count;
      } else if (replyToAlbum === true && typeof replyAlbumCount === "number") {
        // An older album, grouped on the client by timing: take its count,
        // bounded, since it is only ever shown.
        const count = Math.floor(replyAlbumCount);
        if (count > 1 && count <= 50) replyToPreview.albumCount = count;
      }
      resolvedReplyToId = replyToId;
      // A whisper is never a thread root (v1): a reply to a whisper joins the
      // whisper's own thread, if it has one, and otherwise carries only its quote.
      resolvedRootId = isWhisper(parent) ? parent.rootId : (parent.rootId ?? parent._id);
    }
  }

  // View-once bookkeeping, done once here rather than once per open. The
  // roster walk is O(members), but only on an armed send.
  const armed = viewOnce === true && mediaStorageId !== undefined;
  let viewOnceFields: Record<string, any> = {};
  if (armed) {
    // A whisper's recipients are its list, not the roster.
    const others = whisperList
      ? whisperList.length
      : (await roster()).filter(
          (m: any) => m.userId.toString() !== userId.toString()
        ).length;
    // Saved Messages has nobody to receive it, so the sender stands in as the
    // one recipient: they get the single open a recipient would, and the burn
    // follows it as usual. Both halves of the test matter. The name is the
    // canonical marker (`rooms.ensureSavedMessagesRoom`) and must be THIS
    // sender's; the empty roster keeps a squatted `dm:self:` name with real
    // members in it on the ordinary path, where the sender cannot open.
    const self =
      others === 0 && room?.name === `dm:self:${userId.toString()}`;
    viewOnceFields = {
      viewOnce: true,
      viewOnceLive: true,
      viewOnceRecipients: self ? 1 : others,
      ...(self ? { viewOnceSelf: true } : {}),
      viewOnceViewCount: 0,
      viewOnceDeadline: Date.now() + VIEW_ONCE_DEADLINE_MS,
    };
  }

  // ── Location ────────────────────────────────────────────────────────────
  //
  // Validated here rather than believed, for two different reasons that both
  // end in the same code. A malformed pair (NaN, a longitude of 4000, a
  // latitude the client computed from an uninitialised variable) produces a
  // bubble that points at nowhere and cannot be repaired, only deleted. And
  // an out-of-set `liveDurationMs` is the whole safety property of the
  // feature: `liveExpiresAt` is what makes a share stop, so a client able to
  // name its own deadline is a client able to share its position forever.
  //
  // A location-typed message whose coordinates don't survive this is
  // downgraded to `text` rather than refused. Refusing would strand a
  // retry-forever bubble in the sender's pending list for a message no retry
  // can fix — the same reasoning as the child-gate branch in
  // `ChatRepository._postMessage`.
  const wantsLocation = msgType === "location" || msgType === "liveLocation";
  const validCoords =
    wantsLocation &&
    typeof latitude === "number" &&
    typeof longitude === "number" &&
    Number.isFinite(latitude) &&
    Number.isFinite(longitude) &&
    latitude >= -90 &&
    latitude <= 90 &&
    longitude >= -180 &&
    longitude <= 180;
  if (wantsLocation && !validCoords) msgType = "text";
  // The downgrade changed what is being posted, so the posting policy is asked
  // again about what will actually be written: a room that takes locations but
  // not words must not receive words by way of a malformed location.
  if (postKindOf(msgType) !== guardedKind) {
    await assertRoomAllows(
      ctx,
      room,
      userId,
      { kinds: [postKindOf(msgType)] },
      senderUser
    );
  }

  let locationFields: Record<string, any> = {};
  if (validCoords) {
    locationFields = {
      latitude,
      longitude,
      // Dropped rather than clamped when it is nonsense. The bubble draws no
      // ring when this is absent, which is the honest rendering of "the
      // device did not say how sure it was".
      locationAccuracyM:
        typeof locationAccuracyM === "number" &&
        Number.isFinite(locationAccuracyM) &&
        locationAccuracyM > 0
          ? Math.min(locationAccuracyM, 100_000)
          : undefined,
    };
  }

  // Live shares: the deadline, and the flag that puts the row in the sweep's
  // bucket. A `liveLocation` send whose duration is refused becomes an
  // ordinary static `location` — the position the sender chose to share is
  // still shared, it simply does not move. Silently downgrading beats
  // throwing for the reason above, and beats accepting an unbounded share by
  // a much wider margin.
  let liveFields: Record<string, any> = {};
  if (msgType === "liveLocation") {
    if (
      typeof liveDurationMs === "number" &&
      LIVE_SHARE_DURATIONS_MS.includes(liveDurationMs) &&
      // Refused in a Chamber of Secrets room, where `expiresAt` is set. Two
      // self-destruct clocks on one row is a promise the app cannot keep: a
      // 60-second room lifetime deletes an 8-hour share after a minute, and
      // the sharer is told nothing — their publisher simply starts getting
      // "gone" back. Downgraded to a static pin, which the room's own
      // lifetime then governs, exactly as it governs every other message
      // there. The client hides the live options in such a room, so reaching
      // this is a stale screen rather than the normal path.
      expiresAt === undefined
    ) {
      liveFields = {
        liveExpiresAt: Date.now() + liveDurationMs,
        liveUpdatedAt: Date.now(),
        liveShareLive: true,
      };
    } else {
      msgType = "location";
    }
  }

  // Resolve @-mentions — see `resolveMentions` for the five guards and why
  // it is shared with `editMessage`.
  // In a whisper only the list can be named (the guard already refused @everyone).
  const { resolvedMentions, everyone } = await resolveMentions(
    ctx,
    content,
    userId,
    whisperList ? async () => whisperList.map((id: any) => ({ userId: id })) : roster,
    room,
    mentionedUserIds,
    whisperList ? undefined : mentionsEveryone
  );

  // Formatting spans, clamped to the text they describe. Dropped entirely
  // on an armed send for the reason the caption's `hasLink` is below: a
  // sealed photo's caption is content the row must not describe before it
  // is opened, and span offsets are a partial description (they say where
  // the interesting parts are).
  const fmt = armed ? undefined : sanitizeFormatting(content, formatting);
  const armedPosterOk =
    armed && msgType === "videoNote" && (await isMicroPoster(ctx, posterStorageId));

  // Sender-built link preview: text rows only, never armed, and only for a
  // url the text really contains (a preview naming a link the bubble does not
  // show would be a tappable URL that appears nowhere in the message). Every
  // string is capped. A preview that is dropped takes its image with it, or
  // the claimed blob would sit pointed at by nothing until the orphan sweep.
  const cleanPreview = cleanLinkPreview(msgType, armed, content, linkPreview);
  if (
    !cleanPreview &&
    msgType === "text" &&
    mediaStorageId === undefined &&
    posterStorageId !== undefined &&
    fileMode !== "share"
  ) {
    await discardUpload(ctx, posterStorageId, userId);
    posterStorageId = undefined;
  }

  // One timestamp for the row AND the room card. Convex freezes Date.now()
  // per mutation in production, but nothing else does (convex-test, for
  // one), and `migrations.backfillSpoilerPreviews` matches the card to its
  // message by `lastMessageTime === createdAt` — two reads a tick apart
  // made that miss.
  const sentAt = Date.now();
  const vanishUntil = vanishUntilFor(room, sentAt);
  const messageId = await ctx.db.insert("messages", {
    roomId,
    userId,
    content,
    createdAt: sentAt,
    type: msgType,
    mediaStorageId,
    // Deliberately dropped on an armed send. The sealed tile is a fixed size,
    // so the picture's true aspect ratio buys the receiver nothing and is one
    // more thing leaking out of a message whose whole point is to leak
    // nothing until it's opened.
    mediaWidth: armed ? undefined : mediaWidth,
    mediaHeight: armed ? undefined : mediaHeight,
    // Dropped on an armed send for the same reason, and for one more: a
    // filename is content. No UI can arm a document today, so this is
    // defence in depth rather than a live case — but it is the sort of
    // thing that stops being true quietly.
    fileName: armed ? undefined : fileName,
    fileSize: armed ? undefined : fileSize,
    mimeType: armed ? undefined : mimeType,
    // Kept on an armed voice message or video note only; see
    // `viewOnceKeepsDuration`.
    mediaDurationMs:
      armed && !viewOnceKeepsDuration(msgType) ? undefined : mediaDurationMs,
    // THE guard, not a redundancy. An armed row points at a poster only when
    // it is a video note's micro poster, re-checked here against storage so
    // a caller of `sendCore` that skipped `send`'s check cannot write a full
    // frame. `send` has already deleted any other poster (`discardUpload`).
    posterStorageId: armed && !armedPosterOk ? undefined : posterStorageId,
    // Which shared-content tab this belongs in, or nothing. Passing
    // `mediaStorageId !== undefined` rather than `msgType` alone is what
    // keeps a failed upload out of the grid — see `galleryBucketFor`.
    //
    // A whisper stays out of every tab and count by construction: no bucket.
    galleryBucket: whisperList
      ? undefined
      : galleryBucketFor(msgType, mediaStorageId !== undefined, armed),
    // Left absent rather than written `false`, so the LINKS index holds only
    // rows that belong in it. Armed messages are excluded for the same
    // reason they get no bucket: a sealed photo's caption is not shared
    // content anybody may browse. A `formatting` link entity counts too —
    // "check this out" carrying a URL belongs in the LINKS tab exactly as
    // much as the bare URL would have. Whispers are left out of it too.
    ...(!armed &&
    !whisperList &&
    (LINK_PATTERN.test(content) || (fmt?.some((f) => f.type === "link") ?? false))
      ? { hasLink: true }
      : {}),
    ...(fmt ? { formatting: fmt } : {}),
    ...(cleanPreview ? { linkPreview: cleanPreview } : {}),
    expiresAt,
    // Vanish mode / seen-clock secret room: the 24h promise, from the room doc
    // `guardOutgoing` already read, so a send costs nothing extra. No job.
    ...(vanishUntil !== undefined ? { vanishUntil } : {}),
    ...(whisperList ? { whisperTo: whisperList } : {}),
    // Stored so the retry that arrives after this one commits can find it.
    clientId,
    // Bounded: it is a client-made key, and only ever compared.
    ...(typeof albumId === "string" && albumId.length > 0 && albumId.length <= 64
      ? { albumId }
      : {}),
    ...expressionFields,
    ...viewOnceFields,
    // Media spoiler: written only as `true`, and only where there is a
    // picture to hide — an image or video that actually has a blob. A flag on
    // a text, voice message or video note would be a promise no bubble keeps.
    // Independent of `armed`: both may be set, and view-once wins on read.
    ...(mediaSpoiler === true &&
    (msgType === "image" || msgType === "video") &&
    mediaStorageId !== undefined
      ? { mediaSpoiler: true }
      : {}),
    ...locationFields,
    ...liveFields,
    ...(replyToPreview
      ? { replyToId: resolvedReplyToId, replyToPreview, rootId: resolvedRootId }
      : {}),
    ...(resolvedMentions ? { mentions: resolvedMentions } : {}),
    ...(everyone ? { mentionsEveryone: true } : {}),
    // Server-made only: `matches:move` is the one caller, and `send` never
    // passes it through. See the schema field.
    ...(msgType === "gameMove" && gameMove ? { gameMove } : {}),
  });

  // The message's own refs, in the transaction that wrote it. Exclusive for a
  // fresh upload; `fileMode: "share"` is the scheduled release, whose file the
  // scheduled row still holds until the caller lets it go. The poster is the
  // one the row kept, not the one the caller offered (an armed send drops it).
  const shareFiles = fileMode === "share";
  const attach = (storageId: any, field: string) =>
    shareFiles
      ? attachShared(ctx, storageId, { table: "messages", id: messageId.toString(), field })
      : attachFile(ctx, storageId, { table: "messages", id: messageId.toString(), field });
  if (mediaStorageId !== undefined) await attach(mediaStorageId, "mediaStorageId");
  const keptPoster = armed && !armedPosterOk ? undefined : posterStorageId;
  if (keptPoster !== undefined) await attach(keptPoster, "posterStorageId");
  // A sticker is always a share: the sticker row's file is used by every send.
  // Official pack art is permanent and never ref'd.
  if (
    expressionFields.stickerStorageId !== undefined &&
    expressionFields.mediaSource !== "pack"
  ) {
    await attachShared(ctx, expressionFields.stickerStorageId, {
      table: "messages",
      id: messageId.toString(),
      field: "stickerStorageId",
    });
  }

  // Schedule server-side deletion for self-destructing messages
  if (expiresAt !== undefined) {
    await ctx.scheduler.runAt(
      new Date(expiresAt),
      internal.messages.expireMessage,
      { messageId }
    );
  }

  // Hard deadline for an armed photo nobody ever opens. The per-message
  // schedule is the primary mechanism — `gcExpiredViewOnce` is only a repair
  // sweep for anything the scheduler dropped.
  if (armed) {
    await ctx.scheduler.runAfter(
      VIEW_ONCE_DEADLINE_MS,
      internal.messages.burnViewOnce,
      { messageId }
    );
    // A room with exactly one member has no recipients at all, so the
    // "everyone has seen it" condition is already true on arrival. Without
    // this the blob would idle for the full deadline. Saved Messages never
    // lands here: its sender is counted as the recipient (see above).
    if ((viewOnceFields.viewOnceRecipients ?? 0) === 0) {
      await ctx.scheduler.runAfter(
        VIEW_ONCE_BURN_GRACE_MS,
        internal.messages.burnViewOnce,
        { messageId }
      );
    }
  }

  // The share's own deadline. THE mechanism, not a backstop: nothing else
  // stops a live share, because the client that started it may be force-quit,
  // out of battery, or in a tunnel when its time is up. `gcExpiredLiveShares`
  // exists only for the case where this schedule is lost.
  if (liveFields.liveExpiresAt !== undefined) {
    await ctx.scheduler.runAt(
      new Date(liveFields.liveExpiresAt),
      internal.messages.expireLiveLocation,
      { messageId }
    );

    // Starting a share supersedes the sender's previous one in this room.
    // Two live bubbles in one transcript is a UI nobody can read — which of
    // them is you? — and only one of them can be fed anyway, because the
    // client runs a single publisher. Ending the old one here rather than
    // client-side means it also happens when the new share is started from a
    // second device.
    //
    // Bounded by `.take()` and scoped to the currently-live bucket, which is
    // the whole deployment's concurrent shares rather than this room's
    // history — a set measured in tens, not in messages. The cap is a
    // guarantee about the read set, not an expectation about the data: if it
    // is ever hit, the extra share still expires on its own schedule.
    const otherLive = await ctx.db
      .query("messages")
      .withIndex("by_liveLocation_live_expiry", (q: any) =>
        q.eq("liveShareLive", true)
      )
      .take(LIVE_SHARE_SUPERSEDE_SCAN_LIMIT);
    for (const other of otherLive) {
      if (other._id === messageId) continue;
      if (other.roomId.toString() !== roomId.toString()) continue;
      if (other.userId.toString() !== userId.toString()) continue;
      await endLiveShare(ctx, other, Date.now());
    }
  }

  // Update room's last message preview
  // `fmt`, not the raw arg: a spoiler span the sanitizer refused is not on
  // the row, so it must not mask the preview either.
  const preview = roomPreviewFor({
    type: msgType,
    content,
    fileName,
    viewOnce: armed,
    formatting: fmt,
    vanishUntil,
  });
  // The room's burst, for the devices that cannot keep one themselves (see
  // alertBurst.ts). Read off the row before this patch moves it, and stored in
  // the same patch, so it costs neither a read nor a write. A [quiet] send
  // pushes nothing, so it neither starts a burst nor stretches one.
  const prevMessageTime: number | undefined = room.lastMessageTime;
  // A whisper never touches the room doc (no preview, time, burst or @everyone
  // marker): the people on its list get their own `roomUserState` pointer
  // instead, so nobody else's chat list re-runs or reorders.
  const burst = quiet === true || whisperList
    ? null
    : alertBurstStep(prevMessageTime, room.alertBurstAt, sentAt);
  if (whisperList) {
    await noteWhisperSent(ctx, {
      roomId,
      msg: { _id: messageId, userId, createdAt: sentAt, whisperTo: whisperList },
      text: preview,
    });
  } else {
    await ctx.db.patch(roomId, {
      lastMessage: preview,
      lastMessageTime: sentAt,
      lastMessageSenderId: userId,
      ...(burst && burst.burstAt !== room.alertBurstAt
        ? { alertBurstAt: burst.burstAt }
        : {}),
    });
  }

  // The `@` stack for everyone named (see mentions.ts). Explicit mentions are
  // at most 20 and go in this transaction; `@everyone` can be a whole crowd,
  // so it fans out in pages behind the send instead of inside it.
  if (resolvedMentions && resolvedMentions.length > 0) {
    await recordMentions(ctx, {
      roomId,
      messageId,
      createdAt: sentAt,
      userIds: resolvedMentions.map((m) => m.userId),
    });
  }
  if (everyone) {
    await ctx.scheduler.runAfter(0, internal.mentions.fanOutEveryone, {
      roomId,
      messageId,
      senderId: userId,
    });
  }

  // Fire push notifications in background (non-blocking). [quiet] is for a
  // caller that sends its own, better worded push: a game move's "your move"
  // banner collapses per game, where a message push would stack one per move.
  if (quiet === true) return messageId;
  await ctx.scheduler.runAfter(0, internal.notifications.sendMessagePush, {
    roomId,
    messageId,
    senderId: userId,
    senderName: resolvedSenderName,
    content: preview,
    type: msgType,
    // Post-validation, so nobody gets a "mentioned you" banner for a mention
    // that was rejected above and isn't on the stored row.
    mentionedUserIds: resolvedMentions?.map((m: any) => m.userId),
    mentionsEveryone: everyone ? true : undefined,
    // A whisper's push goes to its list only, in its own words.
    ...(whisperList ? { whisperTo: whisperList } : {}),
    // A vanishing message's push carries no text and no seed. See
    // `sendMessagePush`.
    ...(vanishUntil !== undefined ? { vanishing: true } : {}),
    // Mid-burst: quiet on a Mac or a browser for anyone who has not read
    // since the previous message. See alertBurst.ts.
    ...(burst && !burst.alerts && prevMessageTime !== undefined
      ? { burstSince: prevMessageTime }
      : {}),
  });

  return messageId;
}

// ── Live location ───────────────────────────────────────────────────────────
//
// Three mutations and a sweep, and the split between them is the whole design:
//
//   updateLiveLocation  the sharer's device, every ~10-90 s while it moves
//   stopLiveLocation    the sharer, explicitly, at any time
//   expireLiveLocation  the scheduler, at the deadline — THE authority
//   gcExpiredLiveShares a six-hourly repair pass for lost schedules
//
// No mutation anywhere can extend a share. Ending one early is a user action;
// ending one on time is not. That asymmetry is deliberate: a "keep sharing"
// call would turn a time-boxed disclosure into an indefinite one held open by
// whatever software happened to keep calling it, which is precisely the shape
// this feature exists to avoid. Sharing for longer means starting a new share,
// which is a new message the recipients can see arrive.

/**
 * Moves a running live share to a new position.
 *
 * Sender-only, and checked against the row rather than against room
 * membership: a room member who could write coordinates onto somebody else's
 * share would be able to say where that person is, in their name, to everyone
 * watching. There is no legitimate case for it, so there is no branch for it.
 *
 * Returns `{ ok }` rather than throwing on a share that has ended. This is
 * called by a background timer against a deadline the server owns, so "the
 * share you are feeding is over" is an ordinary, expected outcome — the client
 * reads a false and shuts its publisher down. Throwing would put an error in
 * the log for the system working correctly.
 *
 * ## It re-runs `guardOutgoing`, and that is the point
 *
 * This is a write into a room, hours after the write that created it, and the
 * `send` path's comment about the child guard applies with far more force here:
 * "a grant can be revoked while the child is still sitting in the room". A
 * version that checked only the sender's id would mean that for up to eight
 * hours after a share starts:
 *
 *  * a guardian switching location sharing off does not stop it — the one
 *    revocation this feature most needs to honour;
 *  * leaving or being removed from the room does not stop it, so a position
 *    keeps arriving in a room the sharer is no longer in;
 *  * a DM block does not stop it.
 *
 * So the same guard runs on every update, and a refusal ENDS the share rather
 * than merely declining the write. Ending it is what makes the bubble read as
 * finished for everybody, instead of silently going stale while the row still
 * claims to be live.
 *
 * The cost is the guard's handful of indexed reads per update — bounded by
 * `LIVE_UPDATE_MIN_INTERVAL_MS` — which is the price of the checks meaning
 * anything at all after the first second.
 */
export const updateLiveLocation = mutation({
  args: {
    messageId: v.id("messages"),
    userId: v.id("users"),
    latitude: v.number(),
    longitude: v.number(),
    locationAccuracyM: v.optional(v.number()),
  },
  handler: async (
    ctx,
    { messageId, userId, latitude, longitude, locationAccuracyM }
  ) => {
    const msg = await ctx.db.get(messageId);
    if (!msg) return { ok: false, reason: "gone" as const };
    if (msg.userId.toString() !== userId.toString()) {
      return { ok: false, reason: "not_yours" as const };
    }
    if (msg.liveShareLive !== true) {
      return { ok: false, reason: "ended" as const };
    }

    const now = Date.now();

    // The deadline is enforced on read as well as by the scheduler. A job that
    // has not fired yet — the box was busy, the deployment restarted — must not
    // be a window in which the share keeps accepting positions past its time.
    // Ending it here rather than merely refusing the write means the very first
    // late update also cleans the row up.
    if (typeof msg.liveExpiresAt === "number" && msg.liveExpiresAt <= now) {
      await endLiveShare(ctx, msg, msg.liveExpiresAt);
      return { ok: false, reason: "ended" as const };
    }

    // Rate limit. See LIVE_UPDATE_MIN_INTERVAL_MS — the client throttles well
    // below this, so a caller tripping it is a caller that is malfunctioning.
    // Reported as success: the share is fine, this particular fix was simply
    // not worth a write, and telling the publisher otherwise would make it
    // retry and trip it again.
    if (
      typeof msg.liveUpdatedAt === "number" &&
      now - msg.liveUpdatedAt < LIVE_UPDATE_MIN_INTERVAL_MS
    ) {
      return { ok: true, throttled: true };
    }

    // May this person still write into this room, right now? See the header —
    // membership, the child policy and the DM block can all change during a
    // share, and none of them is honoured by a check that ran hours ago.
    try {
      await guardOutgoing(
        ctx,
        msg.roomId,
        userId,
        { media: false, location: true, kinds: ["location"] }
      );
    } catch (_) {
      // Ended, not merely refused. A share whose permission has gone must stop
      // being a live share on everyone's screen, not sit there going quietly
      // stale while the row still says it is running.
      await endLiveShare(ctx, msg, now);
      return { ok: false, reason: "revoked" as const };
    }

    if (
      !Number.isFinite(latitude) ||
      !Number.isFinite(longitude) ||
      latitude < -90 ||
      latitude > 90 ||
      longitude < -180 ||
      longitude > 180
    ) {
      return { ok: false, reason: "bad_position" as const };
    }

    await ctx.db.patch(messageId, {
      latitude,
      longitude,
      locationAccuracyM:
        typeof locationAccuracyM === "number" &&
        Number.isFinite(locationAccuracyM) &&
        locationAccuracyM > 0
          ? Math.min(locationAccuracyM, 100_000)
          : undefined,
      liveUpdatedAt: now,
    });

    // Deliberately no `rooms.lastMessage` bump and no push. A live share moving
    // is not a new message: re-sorting the chat list to the top every ninety
    // seconds for eight hours would make one share look like a conversation,
    // and a banner per fix would be unusable. The transcript updates because
    // `messages:list` is subscribed to this row, which is the entire reason the
    // position lives on the message instead of in a side table.
    return { ok: true, throttled: false };
  },
});

/**
 * Ends a live share early, at the sharer's request.
 *
 * Sender-only for the same reason `updateLiveLocation` is, mirrored: a room
 * member who could stop somebody else's share could silently cut off a person
 * who is relying on being followed home.
 */
export const stopLiveLocation = mutation({
  args: {
    messageId: v.id("messages"),
    userId: v.id("users"),
  },
  handler: async (ctx, { messageId, userId }) => {
    const msg = await ctx.db.get(messageId);
    if (!msg) return { ok: false, reason: "gone" as const };
    // Returned, not thrown, matching `updateLiveLocation` beside it. Both are
    // the same question — "is this yours?" — and answering it two different
    // ways means every reader has to check which is which. A caller that
    // genuinely cannot stop somebody else's share does not need a stack trace.
    if (msg.userId.toString() !== userId.toString()) {
      return { ok: false, reason: "not_yours" as const };
    }
    // Not an error. The share may have hit its deadline in the second between
    // the user seeing the button and pressing it, and "it already stopped" is
    // the outcome they asked for.
    await endLiveShare(ctx, msg, Date.now());
    return { ok: true };
  },
});

/**
 * The scheduled end of a live share. Registered by `send` at the moment the
 * share is created, which is what makes the deadline hold when the sharer's
 * device does not: force-quit, out of battery, in a tunnel, or simply
 * uninstalled.
 *
 * Stamps `liveEndedAt` with the deadline rather than with `Date.now()`, so a
 * job that runs late does not record the share as having run longer than it
 * was allowed to.
 */
export const expireLiveLocation = internalMutation({
  args: { messageId: v.id("messages") },
  handler: async (ctx, { messageId }) => {
    const msg = await ctx.db.get(messageId);
    // Already deleted, already stopped, or superseded. All three are ordinary.
    if (!msg) return;
    await endLiveShare(ctx, msg, msg.liveExpiresAt ?? Date.now());
  },
});

/**
 * Repair sweep for shares whose per-message schedule was lost.
 *
 * A backstop, exactly like `gcExpiredViewOnce` — and the one whose absence
 * would matter most, because the failure it repairs is "a position keeps being
 * broadcast after the person said stop". Runs six-hourly rather than by the
 * minute for the cost reason crons.ts:6-13 gives; the per-message `runAt` is
 * what makes that acceptable, since anything this sweep finds is already a
 * scheduler failure rather than the normal path.
 *
 * Scans `by_liveLocation_live_expiry` as `eq(true).lt(now)`, so it reads only
 * shares that are both running and overdue — see the index comment for why
 * ranging on the deadline alone would walk the whole table.
 */
export const gcExpiredLiveShares = internalMutation({
  args: {},
  handler: async (ctx) => {
    const now = Date.now();
    // Ranged on the flag alone, then filtered in JS, rather than
    // `.lt("liveExpiresAt", now)` in the index. The narrower scan looks better
    // and has a hole: Convex sorts `undefined` ahead of every number, so a row
    // that somehow acquired `liveShareLive: true` WITHOUT a deadline is
    // excluded by the `lt` — invisible to the one sweep whose whole job is
    // catching rows that got away, while sitting permanently at the head of the
    // bucket. `send` writes all three live fields together so it should not
    // happen; this is the backstop, and a backstop with a blind spot is not
    // one. The bucket only ever holds shares that are currently running, so the
    // wider scan is the same order of magnitude either way.
    const live = await ctx.db
      .query("messages")
      .withIndex("by_liveLocation_live_expiry", (q) =>
        q.eq("liveShareLive", true)
      )
      .take(LIVE_SHARE_SUPERSEDE_SCAN_LIMIT);
    let ended = 0;
    for (const msg of live) {
      // A missing deadline reads as overdue. It cannot be honoured, and a live
      // share with no end is the one state this feature must never have.
      const deadline = msg.liveExpiresAt ?? 0;
      if (deadline > now) continue;
      if (await endLiveShare(ctx, msg, msg.liveExpiresAt ?? now)) ended++;
    }
    return { scanned: live.length, ended };
  },
});

/**
 * Marks one reply's denormalized preview as deleted, so its inline tether keeps
 * rendering ("message removed") instead of pointing at a vanished parent.
 * Returns whether it patched; a reply that is already marked, or has no
 * preview, is left alone, which is what makes the job's paging safe to repeat.
 *
 * The preview's copied `mediaStorageId` is a snapshot of the parent's id (see
 * `send`). It is dropped only when that file was REALLY deleted
 * (`deletedStorageIds`, what `releaseMessageBlobs` returned): a forward that
 * keeps the bytes alive keeps the picture in the quote alive too, and dropping
 * the id there would make a live file look unreferenced to
 * `files.gcOrphanedFiles` and blank the quote.
 */
export async function markReplyDeleted(
  ctx: any,
  child: any,
  deletedStorageIds: ReadonlySet<string>,
): Promise<boolean> {
  const existing = child.replyToPreview;
  if (!existing || existing.contentPreview === "__DELETED__") return false;
  const stale = existing.mediaStorageId;
  const drop = stale !== undefined && deletedStorageIds.has(stale.toString());
  const { mediaStorageId: _kept, ...rest } = existing;
  await ctx.db.patch(child._id, {
    replyToPreview: {
      ...(drop ? rest : existing),
      contentPreview: "__DELETED__",
    },
  });
  return true;
}

/**
 * The bounded part of a message ending, whether the user deleted it, it
 * self-destructed, or its author's account or room is going. Every table is
 * capped at `tuning.inlineCap` rows, so one call is about 150 writes and 300
 * reads however popular the message was and a self-destruct on a message with
 * a million reactions cannot fail. `overflow` says something was left (more
 * reactions, answers, replies, a long move history, ...) and the caller must
 * hand the rest to a `message` job; use `removeMessageBounded` to do both.
 *
 * `deletedStorageIds` are the blobs really deleted (a shared file is kept), and
 * ride on the job so its reply sweep strips only those from previews.
 *
 * What it does, all in this transaction: delete the row; repair the room
 * preview (only when it was the newest); release the media; the poll body and
 * the first answers; the game behind a card and its first move bubbles; the
 * challenge body; clear `matchMoves.messageId`; the first reactions, pins,
 * bookmarks and view-once rows; mark the first replies' previews deleted.
 *
 * [msg] must still exist; a caller that may hold a stale copy re-reads it first.
 */
/** Options for the shared message-deletion core. */
export type RemoveOpts = {
  /** Leave `rooms.lastMessage*` alone (vanish burns: no `rooms` patch). */
  keepPreview?: boolean;
};

/**
 * The room's newest NON-whisper message: what `rooms.lastMessage*` shows. A
 * whisper is invisible to the room doc by design, so the newest row may be one;
 * skipping them is a room-level rule, not a per-viewer gate. Bounded: the last
 * [WHISPER_RECOMPUTE_SCAN] rows, then a wider look only if all of those were
 * whispers.
 */
async function newestPublicMessage(ctx: any, roomId: any): Promise<any | null> {
  for (const take of [WHISPER_RECOMPUTE_SCAN, WHISPER_RECOMPUTE_SCAN * 6]) {
    const rows = await ctx.db
      .query("messages")
      .withIndex("by_room_time", (q: any) => q.eq("roomId", roomId))
      .order("desc")
      .take(take);
    const found = rows.find((r: any) => !isWhisper(r));
    if (found || rows.length < take) return found ?? null;
  }
  return null;
}

export async function removeMessageImmediate(
  ctx: any,
  msg: any,
  messageId: any,
  opts: RemoveOpts = {},
): Promise<{ overflow: boolean; deletedStorageIds: string[] }> {
  const cap = tuning.inlineCap;
  let overflow = false;
  const capped = async (query: any) => {
    const r = await deleteCapped(ctx, query, cap);
    if (r.overflow) overflow = true;
  };

  await ctx.db.delete(messageId);

  // A whisper's pointers live on its people's own state rows, not on the room.
  const whisper = isWhisper(msg);
  if (whisper) await noteWhisperRemoved(ctx, msg, roomPreviewFor);

  // Repair the room's last-message preview. Only when the removed message was
  // actually the newest: a mid-history delete would otherwise re-write the
  // room doc and needlessly invalidate every member's listUserRooms
  // subscription.
  //
  // Skipped for a vanish burn (`opts.keepPreview`): the preview of a vanishing
  // message is the neutral line anyway, and a burn must not patch `rooms`,
  // which fans out to every member's chat list.
  //
  // Never for a whisper: it never set the room's preview, so removing it cannot
  // have changed it (and `lastMessageTime === createdAt` could match by chance).
  const room = opts.keepPreview || whisper ? null : await ctx.db.get(msg.roomId);
  if (room && room.lastMessageTime === msg.createdAt) {
    const newest = await newestPublicMessage(ctx, msg.roomId);
    await ctx.db.patch(msg.roomId, {
      lastMessage: newest ? roomPreviewFor(newest) : undefined,
      lastMessageTime: newest ? newest.createdAt : undefined,
      lastMessageSenderId: newest ? newest.userId : undefined,
    });
  }

  // Media, and the video poster that rides with it. Via `releaseMessageBlobs`
  // rather than a bare delete because forwarding re-references a file
  // instead of copying it, so this message may not be the last one pointing at
  // its bytes. That helper also tolerates a file some other path already
  // removed. Not used on the two view-once burn paths: an armed message can be
  // neither forwarded nor given a poster, so there is nothing there to share.
  const deletedStorageIds = await releaseMessageBlobs(ctx, msg);

  // The poll/checklist/event body and the first answers to it. Unconditional:
  // only three message types find anything.
  if (await purgeInteraction(ctx, messageId, cap)) overflow = true;

  // An in-chat game's card: the game goes with it, and so do its move
  // bubbles (the first page here, the rest in the game's own job). One level
  // deep: a move bubble has no game of its own.
  for (const moveId of await purgeMatchForMessage(ctx, messageId, cap)) {
    const move = await ctx.db.get(moveId);
    if (move) await removeMessageBounded(ctx, move, moveId);
  }
  await purgeChallengeForMessage(ctx, messageId);

  // A move whose bubble was just deleted must not keep naming it.
  if (messageId) {
    const moves = await ctx.db
      .query("matchMoves")
      .withIndex("by_message", (q: any) => q.eq("messageId", messageId))
      .take(5);
    for (const m of moves) await ctx.db.patch(m._id, { messageId: undefined });
  }

  await capped(
    ctx.db
      .query("reactions")
      .withIndex("by_message", (q: any) => q.eq("messageId", messageId)),
  );
  // Pins. Room state, but it points at this message: a pin outliving its
  // message is a banner entry that can be neither opened nor cleared.
  await capped(
    ctx.db
      .query("pinnedMessages")
      .withIndex("by_message", (q: any) => q.eq("messageId", messageId)),
  );
  // Bookmarks. Personal rather than room state, but with the same defect if
  // left behind: a saved message that silently isn't there, and no way to clear
  // it, since `bookmarks:unsave` can't find a row for a message it can no
  // longer load.
  await capped(
    ctx.db
      .query("messageBookmarks")
      .withIndex("by_message", (q: any) => q.eq("messageId", messageId)),
  );
  // View-once ledger. Also runs for messages that were never armed, where the
  // scan is a single empty index range.
  await capped(
    ctx.db
      .query("viewOnceViews")
      .withIndex("by_message", (q: any) => q.eq("messageId", messageId)),
  );

  // Child replies, by their `replyToId`.
  const children = await ctx.db
    .query("messages")
    .withIndex("by_replyTo", (q: any) => q.eq("replyToId", messageId))
    .take(cap + 1);
  const gone = new Set(deletedStorageIds);
  for (const child of children.slice(0, cap)) {
    await markReplyDeleted(ctx, child, gone);
  }
  if (children.length > cap) overflow = true;

  return { overflow, deletedStorageIds };
}

/**
 * [removeMessageImmediate], and a `message` job for whatever it left. No push
 * revoke: account and room teardown use this (their messages' pushes are moot).
 */
export async function removeMessageBounded(
  ctx: any,
  msg: any,
  messageId: any,
  opts: RemoveOpts = {},
): Promise<void> {
  const { overflow, deletedStorageIds } = await removeMessageImmediate(
    ctx,
    msg,
    messageId,
    opts,
  );
  if (overflow) {
    await enqueueDeletion(ctx, {
      kind: "message",
      targetId: messageId.toString(),
      args: { deletedStorageIds },
    });
  }
}

/**
 * Everything that has to happen when a message stops existing. The ONE
 * per-message delete for a user's own action: `deleteMessage`, `deleteMany`,
 * `expireMessage` and the moderation paths all come through here, so a
 * dependent added to `removeMessageImmediate` is torn down on every path at
 * once.
 *
 * Bounded (`removeMessageBounded`: the immediate part, a `message` job for the
 * rest), then the push revoke.
 *
 * The only bulk exception is wiping a whole room (`roomCleanup`), which sweeps
 * each dependent table by `roomId` instead, through the same per-table
 * teardown (`purgeMatchesForRoom` -> `eraseMatch`).
 *
 * [msg] must still exist; a caller that may hold a stale copy re-reads it first.
 */
export async function removeMessageAndFanout(
  ctx: any,
  msg: any,
  messageId: any,
  opts: RemoveOpts = {},
) {
  await removeMessageBounded(ctx, msg, messageId, opts);

  // A game move was posted quietly (`sendCore`'s `quiet`): no push of its
  // own to take back, and a long game would schedule one job per move.
  if (msg.type === "gameMove") return;

  // Ask devices that already showed this message to take it back down. See
  // notifications.revokeMessagePushes for what that can and cannot reach.
  await ctx.scheduler.runAfter(0, internal.notifications.revokeMessagePushes, {
    messageId,
    roomId: msg.roomId,
    senderId: msg.userId,
    // A whisper's banner only ever reached its list.
    ...(isWhisper(msg) ? { onlyUserIds: msg.whisperTo } : {}),
  });
}

export const deleteMessage = mutation({
  args: {
    messageId: v.id("messages"),
    userId: v.id("users"),
  },
  handler: async (ctx, { messageId, userId }) => {
    const msg = await ctx.db.get(messageId);
    if (!msg) throw new Error("MESSAGE_NOT_FOUND");

    // Sender only. This is delete-for-everyone — the row leaves the other
    // person's transcript, their gallery and their notification shade — so it
    // is scoped to what the caller themselves said.
    //
    // Room owners used to be allowed here too, and that was worse than it
    // looked: `roomMembers.role` is set at join time and there is no
    // promote/demote mutation anywhere, so in a DM it silently meant "whoever
    // opened the conversation may delete the other person's messages". A
    // moderator's remove-this-post is a different feature with a different
    // audit story, not a side effect of having tapped NEW CHAT first.
    if (msg.userId.toString() !== userId.toString()) {
      throw new Error("NOT_AUTHORIZED");
    }

    await removeMessageAndFanout(ctx, msg, messageId);
  },
});

/** How long after sending a message its author may still edit it.
 *
 * Enforced HERE, against this server's clock, and nowhere else. The client
 * hides its Edit row from the same window (via `messages.now`, skew-corrected)
 * but that is presentation — a device whose clock runs fast could otherwise
 * offer an edit this mutation must then be trusted to refuse. */
export const EDIT_WINDOW_MS = 15 * 60 * 1000;

export const editMessage = mutation({
  args: {
    messageId: v.id("messages"),
    userId: v.id("users"),
    content: v.string(),
    // Re-declared rather than inherited from the original row: an edit that
    // deletes an `@bob` must drop bob's mention, and one that adds it must
    // pass the same five guards a send does. See `resolveMentions`.
    mentionedUserIds: v.optional(v.array(v.id("users"))),
    mentionsEveryone: v.optional(v.boolean()),
    formatting: formattingArg,
  },
  // "OK", or an error-code string for the one refusal the UI can genuinely
  // race into: the window closing between the menu opening and the send.
  // Everything else throws, because nothing the client renders can reach it —
  // the same split `pins.pinMessage` draws between a full room and a missing
  // one.
  returns: v.string(),
  handler: async (
    ctx,
    { messageId, userId, content, mentionedUserIds, mentionsEveryone, formatting }
  ) => {
    await consume(ctx, `edit:${userId}`, MAX_EDITS_PER_MINUTE, 60 * 1000);
    if (content.length > MAX_CONTENT_CHARS) throw new Error(ERR_TOO_LONG);
    const msg = await ctx.db.get(messageId);
    if (!msg) throw new Error("MESSAGE_NOT_FOUND");

    // Sender only — the same scope as `deleteMessage` above, for the same
    // reason: rewriting what somebody said is a strictly stronger power than
    // removing it, so it gets no wider an audience.
    if (msg.userId.toString() !== userId.toString()) {
      throw new Error("NOT_AUTHORIZED");
    }

    // Text only. A caption edit is a different feature (it has to reconcile
    // with the gallery and the sealed-tile rules), and a view-once message is
    // sealed content whose whole contract is that it never changes after
    // arming. `url` is grandfathered wire vocabulary for a text message that
    // is mostly a link — same renderer, same rules.
    const msgType = msg.type ?? "text";
    if (msgType !== "text" && msgType !== "url") throw new Error("NOT_AUTHORIZED");
    if (msg.viewOnce === true) throw new Error("NOT_AUTHORIZED");
    // Ciphertext rows are edited with `e2eeSend.editEncrypted`; this path
    // carries plaintext, which an encrypted room no longer accepts.
    if (isE2eeRow(msg)) throw new Error(ERR_E2EE_PLAINTEXT);

    // The composer refuses an empty send, so an empty edit can only be a bug
    // or a forged call. "Edit to nothing" is deleteMessage with extra steps,
    // and it should be spelled that way.
    if (content.trim().length === 0) throw new Error("EMPTY_CONTENT");

    if (Date.now() - msg.createdAt > EDIT_WINDOW_MS) {
      return "EDIT_WINDOW_EXPIRED";
    }

    // A room being deleted takes no rewrites (tombstoned counts as gone).
    const room = await getLiveRoom(ctx, msg.roomId);
    if (!room) throw new Error("ROOM_NOT_FOUND");
    if (room.e2ee === 1) throw new Error(ERR_E2EE_PLAINTEXT);
    // An edit is a post of text, and a room that no longer takes text (a room
    // made read-only after the message was sent) takes no rewrites either.
    await assertRoomAllows(ctx, room, userId, { kinds: ["text"] });
    // Lazy for the same reason `guardOutgoing`'s is: most edits carry no
    // mentions, and those must not pay for a roster collect.
    // A whisper's mentions may name only its list.
    const whisperEdit = isWhisper(msg);
    let rosterCache: any[] | null = null;
    const roster = whisperEdit
      ? async () => (msg.whisperTo as any[]).map((id: any) => ({ userId: id }))
      : async () =>
          (rosterCache ??= await ctx.db
            .query("roomMembers")
            .withIndex("by_room_user", (q: any) => q.eq("roomId", msg.roomId))
            .collect());

    // The filter, or an edit would be the way around it. Returned as a code
    // like the window refusal above, for the reason `send` returns it.
    try {
      content = await screenOutgoingText(ctx, {
        text: content,
        room,
        roster,
        senderUser: await ctx.db.get(userId),
        roomId: msg.roomId,
        surface: "edit",
      });
    } catch (err) {
      if (err instanceof FilterBlockedError) return ERR_FILTER_BLOCKED;
      throw err;
    }
    const { resolvedMentions, everyone } = await resolveMentions(
      ctx,
      content,
      userId,
      roster,
      room,
      mentionedUserIds,
      whisperEdit ? undefined : mentionsEveryone
    );

    const fmt = sanitizeFormatting(content, formatting);
    // A whisper is never in the LINKS tab, whatever an edit adds.
    const hasLink =
      !whisperEdit &&
      (LINK_PATTERN.test(content) ||
        (fmt?.some((f) => f.type === "link") ?? false));

    // `undefined` on a patch REMOVES the field (the `backfillRoomContent`
    // idiom), which is exactly right for every sparse field here: an edit
    // that deletes the last URL must take the row out of the LINKS index,
    // not leave it there with `hasLink: false` matching nothing.
    await ctx.db.patch(messageId, {
      content,
      edited: true,
      editedAt: Date.now(),
      mentions: resolvedMentions,
      mentionsEveryone: everyone ? true : undefined,
      hasLink: hasLink ? true : undefined,
      formatting: fmt,
      // An edit that removes the previewed url drops the preview and frees its
      // image; one that keeps the url leaves both as they were.
      ...(msg.linkPreview && !content.includes(msg.linkPreview.url)
        ? { linkPreview: undefined, posterStorageId: undefined }
        : {}),
    });
    if (msg.linkPreview && !content.includes(msg.linkPreview.url) && msg.posterStorageId) {
      await releaseFile(ctx, msg.posterStorageId, {
        table: "messages",
        id: messageId.toString(),
        field: "posterStorageId",
      });
    }

    // A mention the edit ADDED joins its target's `@` stack; one it removed is
    // dropped by `mentions.pendingForRoom`, which re-checks the row.
    const before = new Set(
      ((msg as any).mentions ?? []).map((m: any) => m.userId.toString()),
    );
    const added = (resolvedMentions ?? [])
      .map((m) => m.userId)
      .filter((id: any) => !before.has(id.toString()));
    if (added.length > 0) {
      await recordMentions(ctx, {
        roomId: msg.roomId,
        messageId,
        createdAt: msg.createdAt,
        userIds: added,
      });
    }
    if (everyone && (msg as any).mentionsEveryone !== true) {
      await ctx.scheduler.runAfter(0, internal.mentions.fanOutEveryone, {
        roomId: msg.roomId,
        messageId,
        senderId: userId,
      });
    }

    // Repair the room card, but only when this message is what it shows —
    // the `removeMessageAndFanout` guard. A mid-history edit re-writing the
    // room doc would needlessly invalidate every member's listUserRooms
    // subscription. `lastMessageTime` is left alone: an edit must not float
    // the room to the top of anybody's chat list.
    const editedPreview = roomPreviewFor({
      type: msgType,
      content,
      fileName: msg.fileName,
      viewOnce: msg.viewOnce,
      formatting: fmt,
    });
    if (whisperEdit) {
      // The room card never showed a whisper; the previews that name it do.
      await noteWhisperEdited(ctx, msg, editedPreview);
    } else if (room && room.lastMessageTime === msg.createdAt) {
      await ctx.db.patch(msg.roomId, { lastMessage: editedPreview });
    }

    // Deliberately NO push. A typo fix must not re-ring anyone's phone. The
    // shade may keep showing the pre-edit text until it is next dismissed —
    // if that ever matters, `notifications.revokeMessagePushes` plus a fresh
    // alert on the same collapse id is the machinery to replace a banner
    // in place. Consequence accepted alongside: a mention ADDED by an edit
    // never notifies its target.
    //
    // Children's `replyToPreview` snapshots are also left frozen on purpose:
    // a reply quoted what was actually said at the time, and rewriting the
    // quote under it would change what the reply meant.
    return "OK";
  },
});

/** The server's clock, for the client's edit-window gate.
 *
 * The `feed.serverNow` pattern as its own query: the client computes a skew
 * offset once per session and uses it to decide whether to OFFER the Edit
 * row. The mutation above re-checks with its own `Date.now()` either way —
 * this exists so a device that is minutes wrong doesn't render a menu item
 * the server will only ever refuse. */
export const now = query({
  args: {},
  returns: v.number(),
  handler: async () => Date.now(),
});

/** Most messages one forward may carry. See `forwardToRoom`. */
const MAX_FORWARD_MESSAGES = 10;

/** Most messages one bulk delete may remove. See `deleteMany`. */
const MAX_DELETE_MESSAGES = 25;

/**
 * Re-sends [messageIds] into ONE other room.
 *
 * One target room per call, with the client fanning out, rather than a single
 * mutation taking a list of rooms. A Convex mutation is one transaction, so a
 * multi-room version would be all-or-nothing: one blocked DM among five targets
 * would roll back the four that were fine. Per-room also keeps OCC contention
 * scoped to the room being written, lets the UI say *which* target failed, and
 * makes `clientIds` a per-room idempotency key rather than a global one.
 *
 * Deliberately not built on `messages:send`. Calling it via `ctx.runMutation`
 * would run in this same transaction anyway — no isolation, no separate limit
 * budget — while re-reading the roster, re-patching `rooms.lastMessage` and
 * scheduling a push once per message. Instead the guard both paths must agree
 * on is shared (`guardOutgoing`) and the rest is done once for the batch.
 *
 * What is deliberately NOT carried over:
 *  - mentions, so forwarding does not ping people in a room they were never
 *    named in;
 *  - `replyToId`/`replyToPreview`, since the parent is not in this room;
 *  - `viewOnce`, which is refused outright — the client does not even hold an
 *    armed message's storage id, so a "forward" of one would be an empty row.
 *
 * The blob itself is shared rather than copied — a mutation cannot read storage
 * bytes anyway, and re-uploading would double the storage for an identical
 * file. That is what makes `files.releaseMessageBlobs` necessary: before this,
 * every teardown path deleted a message's media unconditionally, which was
 * correct only while exactly one message could ever name a given blob.
 */
export const forwardToRoom = mutation({
  args: {
    sourceRoomId: v.id("rooms"),
    targetRoomId: v.id("rooms"),
    userId: v.id("users"),
    messageIds: v.array(v.id("messages")),
    // One idempotency key per message, same order. The forwarded rows carry
    // them exactly as an original send carries its optimistic bubble's id, so
    // a retry after a dropped ack collapses onto the same rows.
    clientIds: v.optional(v.array(v.string())),
  },
  handler: async (
    ctx,
    { sourceRoomId, targetRoomId, userId, messageIds, clientIds }
  ) => {
    if (messageIds.length === 0) return { forwarded: 0, refused: 0 };
    if (messageIds.length > MAX_FORWARD_MESSAGES) {
      throw new Error("TOO_MANY_MESSAGES");
    }
    // Each forwarded copy is a send, and spends the same budget.
    await throttleSend(ctx, userId, messageIds.length);
    // Not an error worth its own code — the UI has no way to offer it — but
    // writing a room's own messages back into it would look like a bug.
    if (sourceRoomId.toString() === targetRoomId.toString()) {
      throw new Error("SAME_ROOM");
    }

    // The caller must be in the room they are forwarding OUT of, or this is a
    // way to read any message whose id you can guess into a room you control.
    const sourceMembership = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) =>
        q.eq("roomId", sourceRoomId).eq("userId", userId)
      )
      .first();
    if (!sourceMembership) throw new Error("NOT_A_MEMBER");

    // Forwarding OUT of a Chamber of Secrets room is refused entirely.
    // `guardOutgoing` derives `expiresAt` from the TARGET room, so a message
    // written to self-destruct in an hour would land in an ordinary room as a
    // permanent one — the sender's expiry silently laundered away by a reader.
    const sourceRoom = await getLiveRoom(ctx, sourceRoomId);
    if (!sourceRoom) throw new Error("ROOM_NOT_FOUND");
    if (sourceRoom.messageLifetime) throw new Error("SOURCE_IS_EPHEMERAL");
    // Vanishing messages too: forwarding one would launder its promise away.
    if (isVanishRoom(sourceRoom)) throw new Error("SOURCE_IS_EPHEMERAL");

    const sources = await Promise.all(messageIds.map((id) => ctx.db.get(id)));
    // A whisper cannot be forwarded (D7): it would carry the gossip out of its
    // list. One the caller cannot see is simply not there for them.
    if (sources.some((m) => m && isWhisper(m) && canSeeMessage(userId, m, ctx))) {
      throw new Error(ERR_WHISPER_NO_FORWARD);
    }

    // The child media policy is checked against the strongest type in the
    // batch: a child who may not send media may not forward it either, and
    // checking only the first would let one text message carry nine photos.
    //
    // A location anywhere in the batch makes the WHOLE batch a location as far
    // as the guard is concerned, and outranks media — the two gates are
    // separate switches (see LOCATION_POLICY_FLAG) and only one type string can
    // be passed, so the batch has to be described by the permission it most
    // needs. The alternative, checking media and letting a location through on
    // a media grant, is the exact conflation that flag exists to undo.
    // Unioned across the batch rather than collapsed to one type, because a
    // batch genuinely can need both permissions and describing it with one
    // string means the one that wins lets the other through — nine photos
    // forwarded on the strength of a single location in the selection. See
    // `permissionsFor`.
    const batchNeeds = sources.reduce(
      (acc, m) => {
        if (!m) return acc;
        const p = permissionsFor(
          m.type ?? "text",
          m.mediaStorageId !== undefined,
          m.mediaSource
        );
        return {
          media: acc.media || p.media,
          location: acc.location || p.location,
          // Every kind in the batch, so the posting policy refuses the whole
          // forward if any one message is something the target cannot take.
          kinds: [...acc.kinds, ...p.kinds],
        };
      },
      { media: false, location: false, kinds: [] as PostKind[] }
    );

    // A message sent while vanish mode was on keeps its promise after the mode
    // is turned off: refuse the forward whatever the room says now.
    if (sources.some((m) => m && m.vanishUntil !== undefined)) {
      throw new Error("SOURCE_IS_EPHEMERAL");
    }

    const { resolvedSenderName, expiresAt, room: targetRoom } = await guardOutgoing(
      ctx,
      targetRoomId,
      userId,
      { ...batchNeeds, actions: ["forwardIn"] }
    );
    // A forward writes plaintext copies. An encrypted target takes only what the
    // client decrypted and re-encrypted itself (`e2eeSend.sendEncrypted`, the
    // blob and its key reused).
    if (targetRoom?.e2ee === 1) throw new Error(ERR_E2EE_PLAINTEXT);

    let forwarded = 0;
    let refused = 0;
    let newest: {
      type?: string;
      content?: string;
      fileName?: string;
      formatting?: FormattingSpan[];
    } | null = null;
    let newestId: any = null;

    for (let i = 0; i < sources.length; i++) {
      const msg = sources[i];
      // Skipped rather than thrown, so one expired message in a selection does
      // not roll back the nine the user could legitimately forward.
      if (!msg || !canSeeMessage(userId, msg, ctx)) {
        refused++;
        continue;
      }
      // Server-derived, never taken from args — the caller says which room it
      // is forwarding from, and every message has to actually be from there.
      if (msg.roomId.toString() !== sourceRoomId.toString()) {
        refused++;
        continue;
      }
      if (msg.viewOnce === true) {
        refused++;
        continue;
      }
      // Nothing to copy: the server holds no plaintext of an encrypted row.
      if (isE2eeRow(msg)) {
        refused++;
        continue;
      }
      // A live share is refused for the same structural reason a view-once
      // photo is: the copy would be a second row claiming to track a person,
      // with no publisher feeding it and no relationship to the original's
      // deadline. It would freeze at whatever position the sharer happened to
      // be at when somebody else pressed forward — a stale position presented
      // as a live one, in a room the sharer never agreed to be in.
      //
      // A STATIC location forwards fine and does below: it is a fixed pair of
      // numbers the sender already published, which is exactly what forwarding
      // any other message copies.
      if ((msg.type ?? "") === "liveLocation") {
        refused++;
        continue;
      }

      const clientId = clientIds?.[i];
      if (clientId !== undefined) {
        const existing = await ctx.db
          .query("messages")
          .withIndex("by_room_user_client", (q) =>
            q
              .eq("roomId", targetRoomId)
              .eq("userId", userId)
              .eq("clientId", clientId)
          )
          .first();
        if (existing) {
          forwarded++;
          continue;
        }
      }

      const msgType = msg.type ?? "text";
      const copiedAt = Date.now();
      const copyVanishUntil = vanishUntilFor(targetRoom, copiedAt);
      const newId = await ctx.db.insert("messages", {
        roomId: targetRoomId,
        userId,
        content: msg.content ?? "",
        createdAt: copiedAt,
        type: msgType,
        mediaStorageId: msg.mediaStorageId,
        mediaWidth: msg.mediaWidth,
        mediaHeight: msg.mediaHeight,
        fileName: msg.fileName,
        fileSize: msg.fileSize,
        mimeType: msg.mimeType,
        mediaDurationMs: msg.mediaDurationMs,
        posterStorageId: msg.posterStorageId,
        // Recomputed rather than copied. The source's bucket was decided
        // against the source's own storage id and armed flag, and a copy would
        // be a second place for that decision to live.
        galleryBucket: galleryBucketFor(
          msgType,
          msg.mediaStorageId !== undefined,
          false
        ),
        ...(LINK_PATTERN.test(msg.content ?? "") ? { hasLink: true } : {}),
        // The sender's preview travels with the text; its image is the shared
        // posterStorageId attached below.
        ...(msg.linkPreview ? { linkPreview: msg.linkPreview } : {}),
        // Carried, or a forwarded location would arrive as a `location`-typed
        // message with no coordinates — a bubble that renders nothing and can
        // only be deleted. Copied rather than re-derived because unlike the
        // gallery bucket above there is nothing to re-derive: a static share is
        // exactly these two numbers. No live fields are copied, which is
        // structural rather than an omission — the refusal above means a
        // forwarded row can never be a live share.
        latitude: msg.latitude,
        longitude: msg.longitude,
        locationAccuracyM: msg.locationAccuracyM,
        // A GIF or sticker is these fields and nothing else — without them the
        // copy is a `gif` row with no picture. Copied, not re-resolved: the
        // original was validated when it was sent, and a personal sticker its
        // owner has since deleted must still forward as what was said.
        mediaSource: msg.mediaSource,
        mediaUrl: msg.mediaUrl,
        mediaPreviewUrl: msg.mediaPreviewUrl,
        mediaRef: msg.mediaRef,
        stickerId: msg.stickerId,
        stickerStorageId: msg.stickerStorageId,
        stickerFormat: msg.stickerFormat,
        // A spoiler photo forwards as a spoiler: the sender hid it, and
        // forwarding is not a reason to un-hide it in somebody else's room.
        ...(msg.mediaSpoiler === true ? { mediaSpoiler: true } : {}),
        expiresAt,
        ...(copyVanishUntil !== undefined ? { vanishUntil: copyVanishUntil } : {}),
        ...(clientId !== undefined ? { clientId } : {}),
      });

      // The copy shares the source's bytes: its own ref per field, so the file
      // outlives whichever message goes first.
      for (const field of ["mediaStorageId", "posterStorageId", "stickerStorageId"]) {
        await attachShared(ctx, (msg as any)[field], {
          table: "messages",
          id: newId.toString(),
          field,
        });
      }

      // A poll, checklist or event forwards as a FRESH one: same question,
      // same options, no answers. Called unconditionally because the lookup is
      // an empty index range for every other type — the same posture as
      // `purgeInteraction` on the teardown path. See `forkInteraction` for why
      // the tallies deliberately do not travel.
      await forkInteraction(ctx, msg._id, newId, targetRoomId, userId);

      if (expiresAt !== undefined) {
        await ctx.scheduler.runAt(
          new Date(expiresAt),
          internal.messages.expireMessage,
          { messageId: newId }
        );
      }

      forwarded++;
      newest = {
        type: msgType,
        content: msg.content,
        fileName: msg.fileName,
        // Carried so a forwarded spoiler is masked on the target's room card
        // and in its push, the same as the original was.
        formatting: msg.formatting,
      };
      newestId = newId;
    }

    // Once for the batch, not once per message: N patches to one room document
    // all land in the same write set, so only the last would matter anyway —
    // but every one of them contends with concurrent sends into that room.
    if (forwarded > 0 && newest !== null) {
      const targetVanishes = isVanishRoom(targetRoom);
      const preview = roomPreviewFor(
        targetVanishes ? { ...newest, vanishUntil: 1 } : newest,
      );
      await ctx.db.patch(targetRoomId, {
        lastMessage: preview,
        lastMessageTime: Date.now(),
        lastMessageSenderId: userId,
      });

      // One push for the batch as well. Ten banners for one tap on FORWARD is
      // a notification bug, not a notification.
      await ctx.scheduler.runAfter(0, internal.notifications.sendMessagePush, {
        roomId: targetRoomId,
        messageId: newestId,
        senderId: userId,
        senderName: resolvedSenderName,
        content: forwarded === 1 ? preview : `${forwarded} forwarded messages`,
        // Forced to "text" for a batch so the notification renders the count
        // sentence rather than replacing it with a "📷 Image" label.
        type: forwarded === 1 ? (newest.type ?? "text") : "text",
        ...(targetVanishes ? { vanishing: true } : {}),
      });
    }

    return { forwarded, refused };
  },
});

/**
 * Deletes up to [MAX_DELETE_MESSAGES] messages the caller is entitled to.
 *
 * Per-message authorization SKIPS rather than throws, and that is the whole
 * design. A selection made in a gallery can still reach this holding something
 * that isn't the caller's — a message whose sender changed under a stale
 * screen, or simply a client that got it wrong; throwing on the first one would
 * roll back the deletions they were entitled to and leave the UI unable to say
 * which of the twenty was the problem. The `{deleted, refused}` return is what
 * the caller reports.
 *
 * The client is expected to have filtered the selection already — the DELETE
 * action only appears when every selected message is the caller's own — so a
 * non-zero `refused` means the two disagreed, which is exactly when a silent
 * partial success would be worst.
 *
 * Same rule as `deleteMessage`: sender, and only the sender. This is
 * delete-for-everyone, not delete-for-me, so it is scoped to what the caller
 * said themselves — see the note there on why owning the room does not extend
 * it.
 */
export const deleteMany = mutation({
  args: {
    userId: v.id("users"),
    messageIds: v.array(v.id("messages")),
  },
  handler: async (ctx, { userId, messageIds }) => {
    if (messageIds.length === 0) return { deleted: 0, refused: 0 };
    if (messageIds.length > MAX_DELETE_MESSAGES) {
      throw new Error("TOO_MANY_MESSAGES");
    }

    let deleted = 0;
    let refused = 0;

    for (const messageId of messageIds) {
      const msg = await ctx.db.get(messageId);
      // Already gone — an expired ephemeral message, or someone else's delete
      // landing first. Not a refusal: the caller wanted it gone and it is.
      if (!msg) continue;

      if (msg.userId.toString() !== userId.toString()) {
        refused++;
        continue;
      }

      await removeMessageAndFanout(ctx, msg, messageId);
      deleted++;
    }

    return { deleted, refused };
  },
});

/**
 * Everyone [viewer] has blocked. Their messages are left out of every room
 * read below: blocking used to hide a person only in DMs, and in a shared
 * group their messages kept arriving. Read from `blocks`, which changes only
 * when somebody blocks or unblocks, so live queries stay cheap.
 */
async function blockedAuthors(ctx: any, viewer: any): Promise<Set<string>> {
  if (!viewer) return new Set();
  const rows = await ctx.db
    .query("blocks")
    .withIndex("by_user", (q: any) => q.eq("userId", viewer))
    .take(1000);
  return new Set(rows.map((b: any) => b.blockedUserId.toString()));
}

/**
 * One page of [roomId]'s messages past [from], with [hidden] authors left
 * out but the page still filled: the client takes a short page to mean the
 * start of history, so dropping rows without refilling would end scrollback
 * early. Bounded at five extra reads.
 */
async function visiblePage(
  ctx: any,
  roomId: any,
  from: number,
  direction: "older" | "newer",
  want: number,
  hidden: Set<string>,
  viewer: any,
) {
  const out: any[] = [];
  let cursor = from;
  for (let round = 0; round < 5 && out.length < want; round++) {
    const batch = await ctx.db
      .query("messages")
      .withIndex("by_room_time", (q: any) =>
        direction === "older"
          ? q.eq("roomId", roomId).lt("createdAt", cursor)
          : q.eq("roomId", roomId).gt("createdAt", cursor),
      )
      .order(direction === "older" ? "desc" : "asc")
      .take(want);
    const now = Date.now();
    for (const m of batch) {
      if (
        !hidden.has(m.userId.toString()) &&
        !vanishExpired(m, now) &&
        canSeeMessage(viewer, m, ctx)
      ) {
        out.push(m);
      }
    }
    if (batch.length < want) break;
    cursor = batch[batch.length - 1].createdAt;
  }
  return out.slice(0, want);
}

/** A client-supplied page size, kept between 1 and [max]. */
function clampPage(limit: number | undefined, fallback: number, max = 200) {
  return Math.max(1, Math.min(Math.floor(limit ?? fallback), max));
}

export const list = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    limit: v.optional(v.number()),
    // Optional so already-shipped clients keep working. Without it a
    // view-once message still comes back stripped — the viewer just can't be
    // told whether they personally opened it.
    viewerUserId: v.optional(v.id("users")),
  },
  handler: async (ctx, { roomId, limit, viewerUserId }) => {
    // Members only. Through `roomAccess`, not `roomMembers`: see why there.
    if (!(await canReadRoom(ctx, roomId, viewerUserId))) return [];
    const hidden = await blockedAuthors(ctx, viewerUserId);
    // A late deadline job must never let an expired vanishing message render.
    const now = Date.now();
    const msgs = (
      await ctx.db
        .query("messages")
        .withIndex("by_room_time", (q) => q.eq("roomId", roomId))
        .order("desc")
        .take(clampPage(limit, 100))
    ).filter(
      (m) =>
        !hidden.has(m.userId.toString()) &&
        !vanishExpired(m, now) &&
        canSeeMessage(viewerUserId, m, ctx),
    );

    // Do NOT read `users` here. Convex reactivity tracks every doc read, so
    // including `ctx.db.get(msg.userId)` made this subscription re-fire on
    // every user.status flip (online/away/offline) for any author in the
    // list — which then triggered markRoomRead, which patched roomMembers,
    // which refired four other subscriptions. The client resolves the display
    // name from `senderId` through its profile cache.
    //
    // Reactions come through `reactionsFor`, which reads the `reactions`
    // table only for rows flagged as having any. This query is what every
    // viewer of a room holds open, and it re-runs for each of them on every
    // send, edit, reaction and delete in the window — so its per-run cost is
    // very nearly the app's receive latency. It used to be one indexed read
    // per message returned; it is now one range scan plus a read per message
    // somebody actually reacted to.
    const reader = readerFor(ctx);
    const enriched = await Promise.all(
      msgs.map(async (msg) => {
        const reactions = await reactionsFor(ctx, msg);
        const safe = await shapeForReader(
          await sanitizeViewOnce(ctx, msg, viewerUserId),
          reader,
        );
        return { ...safe, reactions };
      })
    );
    return enriched.reverse();
  },
});

export const listBefore = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    beforeTimestamp: v.number(),
    limit: v.optional(v.number()),
    viewerUserId: v.optional(v.id("users")),
  },
  handler: async (ctx, { roomId, beforeTimestamp, limit, viewerUserId }) => {
    if (!(await canReadRoom(ctx, roomId, viewerUserId))) return [];
    const msgs = await visiblePage(
      ctx,
      roomId,
      beforeTimestamp,
      "older",
      clampPage(limit, 30),
      await blockedAuthors(ctx, viewerUserId),
      viewerUserId,
    );

    // Mirrors the no-user-doc-read pattern from `list` above — see comment
    // there for why we never enrich with users in a reactive query.
    const reader = readerFor(ctx);
    const enriched = await Promise.all(
      msgs.map(async (msg) => {
        const reactions = await reactionsFor(ctx, msg);
        const safe = await shapeForReader(
          await sanitizeViewOnce(ctx, msg, viewerUserId),
          reader,
        );
        return { ...safe, reactions };
      })
    );
    return enriched.reverse(); // chronological order
  },
});

// Ascending counterpart to `listBefore`. Only used to walk *back down* toward
// the present after a jump into old history — the newest end of the room is
// owned by the live `list` subscription, so nothing subscribes to this.
export const listAfter = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    afterTimestamp: v.number(),
    limit: v.optional(v.number()),
    viewerUserId: v.optional(v.id("users")),
  },
  handler: async (ctx, { roomId, afterTimestamp, limit, viewerUserId }) => {
    if (!(await canReadRoom(ctx, roomId, viewerUserId))) return [];
    const msgs = await visiblePage(
      ctx,
      roomId,
      afterTimestamp,
      "newer",
      clampPage(limit, 30),
      await blockedAuthors(ctx, viewerUserId),
      viewerUserId,
    );

    // Mirrors the no-user-doc-read pattern from `list` above.
    const reader = readerFor(ctx);
    return await Promise.all(
      msgs.map(async (msg) => {
        const reactions = await reactionsFor(ctx, msg);
        const safe = await shapeForReader(
          await sanitizeViewOnce(ctx, msg, viewerUserId),
          reader,
        );
        return { ...safe, reactions };
      })
    );
  },
});

// A window of history centred on one message, so tapping a reply tether can
// land on a parent that was posted long before anything the client holds —
// without paging the whole gap 40 messages at a time.
//
// Returns the anchor plus `before` older and `after` newer messages,
// chronological, with a flag per side saying whether history continues there.
// `found: false` means the message is gone (deleted) or not in this room.
//
// Messages sharing the anchor's exact `createdAt` fall outside both range
// scans; at millisecond precision that's vanishingly rare, and the client
// dedupes by id anyway.
export const listAround = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    messageId: v.id("messages"),
    before: v.optional(v.number()),
    after: v.optional(v.number()),
    viewerUserId: v.optional(v.id("users")),
  },
  handler: async (ctx, { roomId, messageId, before, after, viewerUserId }) => {
    const anchor = await ctx.db.get(messageId);
    if (
      !anchor ||
      anchor.roomId.toString() !== roomId.toString() ||
      vanishExpired(anchor, Date.now()) ||
      // The anchor used to bypass every filter; a whisper is not found for
      // anyone it was not sent to, exactly like a deleted message.
      !canSeeMessage(viewerUserId, anchor, ctx) ||
      !(await canReadRoom(ctx, roomId, viewerUserId))
    ) {
      return {
        messages: [],
        hasMoreOlder: true,
        hasMoreNewer: true,
        found: false,
      };
    }

    const backCap = Math.min(before ?? 25, 100);
    const fwdCap = Math.min(after ?? 25, 100);

    const older = await ctx.db
      .query("messages")
      .withIndex("by_room_time", (q) =>
        q.eq("roomId", roomId).lt("createdAt", anchor.createdAt)
      )
      .order("desc")
      .take(backCap);
    const newer = await ctx.db
      .query("messages")
      .withIndex("by_room_time", (q) =>
        q.eq("roomId", roomId).gt("createdAt", anchor.createdAt)
      )
      .order("asc")
      .take(fwdCap);

    const hidden = await blockedAuthors(ctx, viewerUserId);
    const now = Date.now();
    const collected = [...older.reverse(), anchor, ...newer].filter(
      (m) =>
        m === anchor ||
        (!hidden.has(m.userId.toString()) &&
          !vanishExpired(m, now) &&
          canSeeMessage(viewerUserId, m, ctx)),
    );

    // Reactions only. Do NOT read `users` here — same reason as `list`.
    const reader = readerFor(ctx);
    const enriched = await Promise.all(
      collected.map(async (msg) => {
        const reactions = await reactionsFor(ctx, msg);
        const safe = await shapeForReader(
          await sanitizeViewOnce(ctx, msg, viewerUserId),
          reader,
        );
        return { ...safe, reactions };
      })
    );

    return {
      messages: enriched,
      hasMoreOlder: older.length === backCap,
      hasMoreNewer: newer.length === fwdCap,
      found: true,
    };
  },
});

// MARK: - Chamber of Secrets: scheduled self-destruction

export const expireMessage = internalMutation({
  args: { messageId: v.id("messages") },
  handler: async (ctx, { messageId }) => {
    const msg = await ctx.db.get(messageId);
    if (!msg) return; // Already deleted (e.g. manually deleted before expiry)

    await removeMessageAndFanout(ctx, msg, messageId);
  },
});

// Paged thread read. Supersedes `getThread` below, which is kept only for
// already-shipped clients.
//
// A thread is `{root} ∪ {m : m.rootId === rootId}` — see the `rootId` comment
// in schema.ts for why the tree is flattened this way. Because `by_root_time`
// is time-ordered, a page is a plain range scan and page N+1 is always a
// prefix-extension of page N: newly-loaded messages can only ever appear
// above what's already on screen, never in the middle of it.
//
// Walks *older*, mirroring `listBefore`: pass the oldest `createdAt` you hold
// as `beforeTimestamp`. The newest end is owned by the room's live
// subscription on the client, so there is deliberately no "load newer".
//
// The root itself carries no `rootId`, so it isn't in the index scan — it's
// unshifted once the scan runs dry (a reply's createdAt always postdates its
// parent's, so the root is unconditionally the head of the thread).
export const getThreadPage = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    rootId: v.id("messages"),
    viewerUserId: v.id("users"),
    beforeTimestamp: v.optional(v.number()),
    limit: v.optional(v.number()),
  },
  handler: async (ctx, { roomId, rootId, viewerUserId, beforeTimestamp, limit }) => {
    // `getThread` has no authorization at all — any messageId reads a thread.
    // Checking here is safe precisely because this query is only ever fetched
    // one-shot, never subscribed: reading `roomMembers` from a live query
    // would make it refire on every `markRoomRead` patch (see the comment on
    // `list` about why reactive queries must stay off shared docs).
    const membership = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) =>
        q.eq("roomId", roomId).eq("userId", viewerUserId)
      )
      .first();
    if (!membership) throw new Error("NOT_A_MEMBER");

    const cap = Math.min(limit ?? 25, 100);

    let q = ctx.db
      .query("messages")
      .withIndex("by_root_time", (ix) =>
        beforeTimestamp === undefined
          ? ix.eq("rootId", rootId)
          : ix.eq("rootId", rootId).lt("createdAt", beforeTimestamp)
      );

    const descendants = await q.order("desc").take(cap);
    const hasMore = descendants.length === cap;
    const nowMs = Date.now();
    const collected = descendants
      .reverse() // chronological
      .filter((m) => !vanishExpired(m, nowMs) && canSeeMessage(viewerUserId, m, ctx));

    // Scan ran dry — prepend the root, unless the caller already has it.
    if (!hasMore) {
      const root = await ctx.db.get(rootId);
      if (
        root &&
        root.roomId.toString() === roomId.toString() &&
        (beforeTimestamp === undefined || root.createdAt < beforeTimestamp) &&
        !vanishExpired(root, nowMs) &&
        canSeeMessage(viewerUserId, root, ctx)
      ) {
        collected.unshift(root);
      }
    }

    // Reactions only. Do NOT read `users` here — same reason as `list`.
    const reader = readerFor(ctx);
    const enriched = await Promise.all(
      collected.map(async (msg) => {
        const reactions = await reactionsFor(ctx, msg);
        const safe = await shapeForReader(
          await sanitizeViewOnce(ctx, msg, viewerUserId),
          reader,
        );
        return { ...safe, reactions };
      })
    );

    return { messages: enriched, hasMore };
  },
});

// ─────────────────────────────── View-once media ─────────────────────────────

/** Drops every ledger row for one message. Shared by all three delete paths. */
export async function purgeViewOnceViews(ctx: any, messageId: any) {
  const rows = await ctx.db
    .query("viewOnceViews")
    .withIndex("by_message", (q: any) => q.eq("messageId", messageId))
    .collect();
  for (const r of rows) await ctx.db.delete(r._id);
}

/**
 * A 32-hex-character ticket. `crypto.getRandomValues` is available in Convex's
 * runtime; `Math.random` would not be acceptable here, since guessing a nonce
 * is guessing a photo.
 */
function mintNonce(): string {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

/**
 * Hands out a download ticket for a view-once photo, spending the caller's one
 * view in the same breath.
 *
 * The view is recorded at GRANT time rather than when the picture is dismissed.
 * That ordering is the whole security property: a client that crashes, force
 * quits, or simply lies about having closed the image has still spent its view,
 * because it could not have obtained the ticket otherwise.
 *
 * Returns one of:
 *   { nonce, expiresInMs } — go fetch it
 *   { alreadyViewed: true } — spent, and past the retry window
 *   { gone: true }          — burned, expired, deleted, or never armed
 */
export const openViewOnce = mutation({
  args: { messageId: v.id("messages"), userId: v.id("users") },
  handler: async (ctx, { messageId, userId }) => {
    const msg = await ctx.db.get(messageId);
    // A whisper someone is not on answers exactly like a message that is gone.
    if (!msg || !canSeeMessage(userId, msg, ctx)) return { gone: true };

    // Membership, and the child guard on top of it. `send` re-checks the child
    // policy on every call because a guardian can revoke a grant while the
    // child is still sitting in the room; opening media has to be re-checked
    // for exactly the same reason, or revocation would only take effect for
    // photos that haven't been sent yet.
    const membership = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) =>
        q.eq("roomId", msg.roomId).eq("userId", userId)
      )
      .first();
    if (!membership) throw new Error("NOT_A_MEMBER");

    const policy = await childPolicyOf(ctx, userId);
    if (policy !== null) {
      if (!(await childMayUseRoom(ctx, userId, msg.roomId))) {
        throw new Error(ERR_APPROVAL_REQUIRED);
      }
      if (!policy.mediaEnabled) throw new Error(ERR_NOT_ALLOWED);
    }

    if (msg.viewOnce !== true || !msg.mediaStorageId) return { gone: true };

    // The sender gets no reopen path, and this is a security decision rather
    // than a UX one. There is no authentication here — `userId` is a plain
    // argument — and a message's sender id is visible to everyone who receives
    // it. A "the sender may always look again" branch is therefore an oracle
    // any recipient can drive: pass the sender's id, get unlimited views.
    //
    // The one exception is Saved Messages, where `send` counted the sender as
    // the single recipient (`viewOnceSelf`). That is not a reopen path: the
    // sender goes through the same ledger as any recipient below, so they get
    // exactly one open and the burn follows it.
    if (
      msg.userId.toString() === userId.toString() &&
      msg.viewOnceSelf !== true
    ) {
      return { gone: true };
    }

    const now = Date.now();
    const existing = await ctx.db
      .query("viewOnceViews")
      .withIndex("by_message_user", (q) =>
        q.eq("messageId", messageId).eq("userId", userId)
      )
      .first();

    if (existing) {
      // Same ticket, not a fresh one. Re-minting would be indistinguishable
      // from granting a second view; handing back the still-live ticket is
      // just letting the first download finish over a bad connection.
      if (
        existing.grantNonce &&
        existing.grantExpiresAt &&
        now < existing.grantExpiresAt
      ) {
        return {
          nonce: existing.grantNonce,
          expiresInMs: existing.grantExpiresAt - now,
        };
      }
      return { alreadyViewed: true };
    }

    // Somebody who joined after the photo was sent may still open it, but must
    // not be able to satisfy the burn condition on the real recipients' behalf.
    const countsToward = membership.joinedAt <= msg.createdAt;

    const nonce = mintNonce();
    await ctx.db.insert("viewOnceViews", {
      messageId,
      roomId: msg.roomId,
      userId,
      viewedAt: now,
      countsToward,
      grantNonce: nonce,
      grantExpiresAt: now + VIEW_ONCE_NONCE_TTL_MS,
    });

    if (countsToward) {
      const seen = (msg.viewOnceViewCount ?? 0) + 1;
      await ctx.db.patch(messageId, { viewOnceViewCount: seen });
      if (seen >= (msg.viewOnceRecipients ?? 0)) {
        // Everyone has had their look. Wait out the grace period before
        // deleting, or we would pull the file out from under the download this
        // very grant just authorized.
        await ctx.scheduler.runAfter(
          VIEW_ONCE_BURN_GRACE_MS,
          internal.messages.burnViewOnce,
          { messageId }
        );
      }
    }

    return { nonce, expiresInMs: VIEW_ONCE_NONCE_TTL_MS };
  },
});

/**
 * Validates a download ticket and reports which blob to stream. Internal, and
 * called only by the `/viewOnce` HTTP action — the storage id it returns must
 * never reach a client.
 */
export const resolveViewOnceGrant = internalQuery({
  args: {
    messageId: v.id("messages"),
    userId: v.id("users"),
    nonce: v.string(),
  },
  handler: async (ctx, { messageId, userId, nonce }) => {
    const row = await ctx.db
      .query("viewOnceViews")
      .withIndex("by_message_user", (q) =>
        q.eq("messageId", messageId).eq("userId", userId)
      )
      .first();
    if (!row || row.grantNonce !== nonce) return null;
    if (!row.grantExpiresAt || Date.now() >= row.grantExpiresAt) return null;

    const msg = await ctx.db.get(messageId);
    if (!msg || msg.viewOnce !== true || !msg.mediaStorageId) return null;
    // The type rides along so the HTTP action can pick a Content-Type the
    // player will accept; see `viewOnceContentType` in http.ts.
    return { storageId: msg.mediaStorageId, type: msg.type ?? "image" };
  },
});

/**
 * The part of a burn both burn paths share: every blob the message owns goes,
 * and the fields that point at them are cleared. Returned as a patch so each
 * caller writes the row once.
 *
 * The poster goes too: a video note's micro poster is part of the message,
 * and the ghost bubble has nothing left to draw it for. A row armed by an
 * older server, or by a path nobody has written yet, must not keep a frame
 * after the media it was taken from is gone either. `releaseRowFiles` skips an
 * absent id, so the common case costs nothing.
 */
async function burnBlobs(ctx: any, msg: any): Promise<Record<string, any>> {
  await releaseRowFiles(ctx, "messages", msg);
  return {
    mediaStorageId: undefined,
    posterStorageId: undefined,
    mediaWidth: undefined,
    mediaHeight: undefined,
    // The caption goes with the picture: a ghost bubble has nothing to say,
    // and `content` is also what search, quotes and exports would otherwise
    // keep serving for a message that promised to leave nothing behind. The
    // field is a required string, so it is emptied, not unset. Its sidecars
    // (spans, link flag, mention names) describe that text and go with it.
    content: "",
    formatting: undefined,
    hasLink: undefined,
    linkPreview: undefined,
    mentions: undefined,
    fileName: undefined,
    viewOnceBurnedAt: Date.now(),
    viewOnceDeadline: undefined,
    // Drops the row out of the sweep's index bucket entirely — see the
    // `viewOnceLive` comment in schema.ts.
    viewOnceLive: undefined,
  };
}

/**
 * Deletes the blob and leaves the message behind as a ghost.
 *
 * Idempotent, and deliberately so: it is reachable from the per-message
 * deadline schedule, from the "everyone has seen it" schedule, and from the
 * repair sweep, and any two of those can land on the same message.
 */
export const burnViewOnce = internalMutation({
  args: { messageId: v.id("messages") },
  handler: async (ctx, { messageId }) => {
    const msg = await ctx.db.get(messageId);
    if (!msg || msg.viewOnce !== true || !msg.mediaStorageId) return;

    // The ROW SURVIVES. Clearing these fields is what flips every client to the
    // greyed ghost bubble, reactively, without deleting anyone's transcript.
    await ctx.db.patch(messageId, await burnBlobs(ctx, msg));
    // Tickets outlive their usefulness the moment the file is gone.
    const rows = await ctx.db
      .query("viewOnceViews")
      .withIndex("by_message", (q) => q.eq("messageId", messageId))
      .collect();
    for (const r of rows) {
      if (r.grantNonce !== undefined) {
        await ctx.db.patch(r._id, {
          grantNonce: undefined,
          grantExpiresAt: undefined,
        });
      }
    }
  },
});

/**
 * Repair sweep for armed photos past their deadline. The per-message
 * `runAfter` scheduled in `send` is the primary mechanism — this only catches
 * what the scheduler dropped (a restart mid-flight, a backfilled row), which is
 * why six hours is frequent enough.
 *
 * The index leads with `viewOnce` on purpose: Convex has no sparse indexes and
 * sorts `undefined` ahead of every number, so ranging on the deadline alone
 * would walk every message in the deployment.
 */
export const gcExpiredViewOnce = internalMutation({
  args: {},
  handler: async (ctx) => {
    const SWEEP_LIMIT = 200;
    const due = await ctx.db
      .query("messages")
      .withIndex("by_viewOnce_live_deadline", (q) =>
        q.eq("viewOnceLive", true).lt("viewOnceDeadline", Date.now())
      )
      .take(SWEEP_LIMIT);

    let burned = 0;
    for (const msg of due) {
      await ctx.db.patch(msg._id, await burnBlobs(ctx, msg));
      burned++;
    }
    return { scanned: due.length, burned };
  },
});

/**
 * Recomputes the recipient snapshot for a room's live view-once photos.
 *
 * Called when membership changes. Without it, someone leaving a room without
 * opening a photo pins that blob until its 14-day deadline, even though every
 * remaining recipient has already seen it. Bounded by design: only armed,
 * unburned messages in one room.
 */
export const recountViewOnceRecipients = internalMutation({
  args: { roomId: v.id("rooms") },
  handler: async (ctx, { roomId }) => {
    const roster = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q) => q.eq("roomId", roomId))
      .collect();
    const memberIds = new Set(roster.map((m) => m.userId.toString()));

    const recent = await ctx.db
      .query("messages")
      .withIndex("by_room_time", (q) => q.eq("roomId", roomId))
      .order("desc")
      .take(200);

    for (const msg of recent) {
      if (msg.viewOnce !== true || !msg.mediaStorageId) continue;
      // A Saved Messages row keeps its sender as a recipient, or this would
      // recount it to zero and burn it before they ever opened it.
      const recipients = isWhisper(msg)
        ? // A whisper's recipients are the people on its list who are still here.
          (msg.whisperTo as any[]).filter((id: any) => memberIds.has(id.toString())).length
        : roster.filter((m) => m.userId.toString() !== msg.userId.toString())
            .length + (msg.viewOnceSelf === true ? 1 : 0);
      // Only count views from people who are still here — a departed member's
      // row would otherwise keep inflating the tally.
      const rows = await ctx.db
        .query("viewOnceViews")
        .withIndex("by_message", (q) => q.eq("messageId", msg._id))
        .collect();
      const seen = rows.filter(
        (r) => r.countsToward && memberIds.has(r.userId.toString())
      ).length;

      if (
        recipients !== msg.viewOnceRecipients ||
        seen !== msg.viewOnceViewCount
      ) {
        await ctx.db.patch(msg._id, {
          viewOnceRecipients: recipients,
          viewOnceViewCount: seen,
        });
      }
      if (seen >= recipients) {
        await ctx.scheduler.runAfter(
          VIEW_ONCE_BURN_GRACE_MS,
          internal.messages.burnViewOnce,
          { messageId: msg._id }
        );
      }
    }
  },
});

// ──────────────────────── Delivery + read receipts ───────────────────────────

/**
 * The newest sequence number at or before [cursor] in [roomId]: where the read
 * position lands when a client says it has read up to a message's `createdAt`.
 *
 * Takes the highest `seq` of the few newest candidates rather than the first
 * row: sequence order matches `createdAt` order except for two mutations that
 * committed out of clock order (a few ms), and an earlier-stamped message that
 * got the later number must still count as read. See `roomStateCore.ts`.
 */
async function resolveReadSeq(ctx: any, roomId: any, cursor: number): Promise<number> {
  const rows = await ctx.db
    .query("messages")
    .withIndex("by_room_time", (q: any) => q.eq("roomId", roomId).lte("createdAt", cursor))
    .order("desc")
    // 8: covers a burst of concurrent sends committing out of clock order in a
    // busy room; each is a small read only when the cursor moves.
    .take(8);
  let seq = 0;
  // A whisper has no seq (it never counts in room-wide unread), so it is skipped.
  for (const m of rows) if ((m.seq ?? 0) > seq) seq = m.seq;
  if (seq > 0 || rows.length < 8) return seq;
  // Eight rows and none had a seq: a run of whispers. Look further back, once.
  const more = await ctx.db
    .query("messages")
    .withIndex("by_room_time", (q: any) => q.eq("roomId", roomId).lte("createdAt", cursor))
    .order("desc")
    .take(WHISPER_RECOMPUTE_SCAN * 2);
  for (const m of more) if ((m.seq ?? 0) > seq) seq = m.seq;
  return seq;
}

/**
 * `markRoomRead` for a membership on the C1 tables. Reads `roomReceipts` for
 * the early return, resolves the read position from the message index (not the
 * room doc), then patches the viewer's private `roomUserState` and their public
 * `roomReceipts`. Writes no `roomMembers` row.
 */
async function markReadWithState(
  ctx: any,
  a: {
    roomId: Id<"rooms">;
    userId: Id<"users">;
    upTo: number | undefined;
    vanish: boolean | undefined;
    vanishCounts: boolean | undefined;
    state: any;
  },
): Promise<void> {
  const { roomId, userId, upTo, vanish, vanishCounts, state } = a;
  await noteEngaged(ctx, userId);

  let receipt = await receiptOf(ctx, roomId, userId);
  if (!receipt) {
    // Self-heal a state row whose receipts row is missing.
    const member = await ctx.db
      .query("roomMembers")
      .withIndex("by_room_user", (q: any) => q.eq("roomId", roomId).eq("userId", userId))
      .first();
    if (!member) return;
    const seen = await seenVisibilityOf(ctx, userId);
    const id = await ctx.db.insert("roomReceipts", {
      roomId,
      userId,
      vanishSeenAt: member.joinedAt,
      ...(seen !== undefined ? { seenVisibility: seen } : {}),
    });
    receipt = await ctx.db.get(id);
  }

  // Two positions. `newest` is private: the newest thing THIS member can see,
  // whispers included. `pubNewest` is what every PUBLIC cursor (lastReadAt,
  // readClock, receiptMoves, delivered) may move to: the room's last message
  // time and never a whisper's, or an outsider reading `getReadState` would see
  // a cursor parked exactly on a whisper and know it exists. The room doc is
  // read only for a member who has a whisper (state.whisperLast), so a room
  // with none costs what it always did.
  const hasWhisper = state.whisperLast !== undefined;
  let newest: number;
  let pubNewest: number;
  if (upTo !== undefined) {
    newest = Math.min(upTo, Date.now());
    pubNewest = newest;
    if (hasWhisper) {
      const room = await getLiveRoom(ctx, roomId);
      pubNewest = Math.min(newest, room?.lastMessageTime ?? 0);
    }
  } else {
    const room = await getLiveRoom(ctx, roomId);
    pubNewest = room?.lastMessageTime ?? 0;
    newest = Math.max(pubNewest, state.whisperLast?.at ?? 0);
  }
  const countsVanish = vanish === true && vanishCounts === true;
  const pubMoves = (receipt.lastReadAt ?? 0) < pubNewest;
  const privMoves = hasWhisper && (state.readAt ?? 0) < newest;
  if (!pubMoves && !privMoves) {
    if (countsVanish && receipt.vanishSeenAt < (receipt.lastReadAt ?? 0)) {
      await ctx.db.patch(receipt._id, { vanishSeenAt: receipt.lastReadAt });
      await vanishAfterRead(ctx, roomId, userId, Date.now());
    }
    // Already at the newest: a whisper counter that is somehow still up is stale.
    if ((state.whisperUnread ?? 0) > 0 && (state.whisperLast?.at ?? 0) <= Math.max(receipt.lastReadAt ?? 0, state.readAt ?? 0)) {
      await ctx.db.patch(state._id, { whisperUnread: undefined });
    }
    return;
  }
  await consume(ctx, `read:${userId}`, MAX_READS_PER_MINUTE, 60 * 1000);

  const clock = Date.now();
  // The private cursor (state.readAt, whisper unread) and the public one.
  const cursor = upTo !== undefined ? Math.min(upTo, clock) : clock;
  const pubCursor = upTo !== undefined ? Math.min(cursor, pubNewest) : cursor;
  const resolved = await resolveReadSeq(ctx, roomId, pubCursor);
  const readSeq = Math.max(state.readSeq, resolved);

  // Own runs the new position has passed are dropped or trimmed.
  const runs = (state.ownRuns ?? [])
    .filter((r: any) => r.to > readSeq)
    .map((r: any) => (r.from <= readSeq ? { from: readSeq + 1, to: r.to } : r));
  const statePatch: Record<string, unknown> = {};
  if (readSeq !== state.readSeq) statePatch.readSeq = readSeq;
  if (state.readAt !== cursor) statePatch.readAt = cursor;
  // The same patch zeroes this member's whisper counter, when the read reaches
  // their newest whisper (a whisper newer than the cursor stays unread).
  if ((state.whisperUnread ?? 0) > 0 && (state.whisperLast?.at ?? 0) <= cursor) {
    statePatch.whisperUnread = undefined;
  }
  if (runs.length !== (state.ownRuns ?? []).length ||
      JSON.stringify(runs) !== JSON.stringify(state.ownRuns ?? [])) {
    statePatch.ownRuns = runs.length > 0 ? runs : undefined;
  }
  if (state.ownOverflow === true) {
    // Own messages above the old position were not tracked, so only a read that
    // reaches the room's newest message proves none are left.
    const room = await ctx.db.get(roomId);
    if (room && readSeq >= (room.lastSeq ?? 0)) statePatch.ownOverflow = undefined;
  }
  if (Object.keys(statePatch).length > 0) await ctx.db.patch(state._id, statePatch);

  // Public cursors move only when a PUBLIC message is newer than they are. A
  // read that only reaches a whisper writes nothing an outsider can observe.
  if (pubMoves) {
    const deliveredBefore = receipt.lastDeliveredAt ?? 0;
    await appendReceiptMove(ctx, receipt, "read", {
      before: receipt.lastReadAt ?? 0,
      upTo: pubCursor,
      at: clock,
    });
    if (pubCursor > deliveredBefore) {
      await appendReceiptMove(ctx, receipt, "delivered", {
        before: deliveredBefore,
        upTo: pubCursor,
        at: clock,
      });
    }
    await ctx.db.patch(receipt._id, {
      lastReadAt: pubCursor,
      readClock: clock,
      lastDeliveredAt: Math.max(deliveredBefore, pubCursor),
      ...(pubCursor > deliveredBefore ? { deliveredClock: clock } : {}),
      ...(countsVanish ? { vanishSeenAt: Math.max(receipt.vanishSeenAt, pubCursor) } : {}),
    });
  }
  if (countsVanish) await vanishAfterRead(ctx, roomId, userId, clock);

  await scheduleReadDismiss(ctx, { userId, roomId, membership: state });
}

/**
 * Mark a room as "read up to now" for the given user. Persisted on the
 * member's `roomUserState` / `roomReceipts` rows so the relationship is
 * O(rooms × members) rather than O(messages × members).
 *
 * Advances `lastDeliveredAt` in the same patch: you cannot read a message your
 * device does not have, so a read cursor ahead of the delivery cursor would be
 * a state the UI has no honest tick for. Doing it here rather than leaving it
 * to `markRoomDelivered` also means a recipient running a build too old to know
 * that mutation exists still moves the sender from one tick to two the moment
 * they open the room.
 *
 * Idempotent — calling repeatedly only updates the timestamps.
 */
export const markRoomRead = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    // `createdAt` of the newest message the client has on screen. When given
    // it is both the guard's bar and the cursor written, and the room
    // document is not read at all — see below for why that is the point.
    upTo: v.optional(v.number()),
    // Vanish mode. `vanish`: the client says this room is vanishing (vanish
    // mode on, or a secret room on the "seen" clock). Absent/false = a normal
    // room, and NOTHING below this line costs a thing: no read, no write.
    // `vanishCounts`: this read may be shared, i.e. the reader hides nothing
    // (`visibility.seen != "nobody"`), or opted in globally or for this chat.
    // The membership row is already loaded, so the server cannot check it for
    // free; a modified client can only expose its OWN reads, which is fine.
    vanish: v.optional(v.boolean()),
    vanishCounts: v.optional(v.boolean()),
  },
  handler: async (ctx, { roomId, userId, upTo, vanish, vanishCounts }) => {
    // C1: a membership lives on `roomUserState` / `roomReceipts` and never
    // touches `roomMembers` (which would re-run every roster query).
    const state = await stateOf(ctx, roomId, userId);
    if (!state) return; // not a member, silently no-op
    await markReadWithState(ctx, { roomId, userId, upTo, vanish, vanishCounts, state });
  },
});

/**
 * Mark a room as delivered up to a message for the given user — the second
 * tick.
 *
 * Called by a recipient's client when it learns the room has moved but the
 * user has not opened it: the message is on the device, and that is all this
 * claims. Not called per message. The client fires it at most once per room
 * per burst of new traffic, and the guard in [advanceDelivered] drops even
 * that when the cursor is already past what it reports, so a chatty or
 * looping client cannot turn this into a write per message.
 *
 * `upTo` is the `createdAt` of the newest message the device actually holds,
 * the same contract `markRoomRead` has. Without it the cursor was stamped
 * `Date.now()`, which also claimed any message sent in the gap between the
 * device's last update and this call, one the device had never seen. Clients
 * from before the argument send none and get the room's newest message, which
 * is what the old stamp meant, minus claiming the future.
 */
export const markRoomDelivered = mutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    upTo: v.optional(v.number()),
  },
  handler: async (ctx, { roomId, userId, upTo }) => {
    await advanceDelivered(ctx, roomId, userId, upTo);
  },
});

/**
 * The same move, reported by the recipient's PHONE rather than the app: the
 * notification extension (iOS) or the push handler (Android) posts it back
 * the moment the push lands, app running or not. See `http.ts`
 * `/receipts/delivered`, which has already checked the push's signature —
 * that check is the authentication, so this is internal.
 */
export const markDeliveredByPush = internalMutation({
  args: {
    roomId: v.id("rooms"),
    userId: v.id("users"),
    upTo: v.number(),
  },
  handler: async (ctx, { roomId, userId, upTo }) => {
    await advanceDelivered(ctx, roomId, userId, upTo);
  },
});

/**
 * Moves [userId]'s delivery cursor in [roomId] up to [upTo] (or the room's
 * newest message), logging the move. No-op when it would not move.
 *
 * The no-op matters beyond write volume: patching a roomMembers row re-fires
 * `getReadState` for every member of the room and `listUserRooms` for this
 * one, so a patch that says nothing new is a rebuild of the sender's receipt
 * stream for nothing. It is also what makes the push path safe to repeat: the
 * app and the extension both reporting the same message is one write.
 */
async function advanceDelivered(
  ctx: any,
  roomId: Id<"rooms">,
  userId: Id<"users">,
  upTo: number | undefined,
): Promise<void> {
  // A delivery report moves the member's `roomReceipts` row only. No
  // `roomMembers`, no `roomUserState`, no room doc: it re-runs nothing but the
  // read-state / seen-by views. No receipt row: not a member, silently no-op.
  const receipt = await receiptOf(ctx, roomId, userId);
  if (!receipt) return;
  let to: number;
  if (upTo === undefined) {
    const room = await getLiveRoom(ctx, roomId);
    if ((room?.memberCount ?? 0) > DELIVERY_MEMBER_LIMIT) return;
    to = room?.lastMessageTime ?? 0;
  } else {
    to = Math.min(upTo, Date.now());
  }
  const at = receipt.lastDeliveredAt ?? 0;
  if (at >= to) return;
  // A whisper's push delivery proof must not move the PUBLIC delivered cursor
  // past the room's last public message. Only a member holding a whisper can be
  // affected, so only they pay the extra room read.
  const st = await stateOf(ctx, roomId, userId);
  if (st?.whisperLast !== undefined) {
    const room = await getLiveRoom(ctx, roomId);
    to = Math.min(to, room?.lastMessageTime ?? 0);
    if (at >= to) return;
  }
  const now = Date.now();
  await appendReceiptMove(ctx, receipt, "delivered", { before: at, upTo: to, at: now });
  await ctx.db.patch(receipt._id, { lastDeliveredAt: to, deliveredClock: now });
}

/**
 * Returns each member's delivery and read cursors for a room, each filtered by
 * the visibility control that actually describes it.
 *
 * `lastReadAt` — gated on the reader's `seen` level, which is what the
 * visibility screen calls SEND READ RECEIPTS:
 *
 *   reader.visibility.seen = "public"  → visible to anyone
 *   reader.visibility.seen = "friends" → visible only to the reader's friends
 *   reader.visibility.seen = "nobody"  → hidden
 *   (unset reads as "friends" — visibility.ts's DEFAULT_LEVEL)
 *
 * `lastDeliveredAt` — gated on `seen` as well, by product decision. Both ticks
 * past the first are therefore one switch: a user who turns SEND READ RECEIPTS
 * off reports neither delivery nor reads, and senders see a single tick for
 * them forever.
 *
 * This is the strict reading, chosen over gating delivery on `lastSeen`. The
 * `lastSeen` variant would have lit the second tick by default (that control
 * defaults to visible) at the cost of making a second, weaker promise about the
 * same underlying fact — and of putting delivery inside visibility.ts's
 * GUARDIAN_BYPASS, where a guardian would read a child's delivery cursor
 * whatever the child had set. Under `seen`, which is deliberately NOT in that
 * set, both cursors stay the child's to withhold.
 *
 * `seen` defaults to "friends" (2026-10-07; it was "nobody", which left every
 * message in the app on one tick until the recipient opted in). Change that
 * default in visibility.ts, never by loosening the gate here.
 *
 * Either cursor comes back `null` when the viewer may not have it, rather than
 * 0: the shape still distinguishes "withheld" from "behind everything", which
 * matters if the two gates ever diverge again. A row with neither is omitted
 * entirely, so the client can fold over what it is given without a second
 * filter.
 *
 * The viewer's own row is always returned in full.
 */
export const getReadState = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    viewerUserId: v.id("users"),
  },
  handler: async (ctx, { roomId, viewerUserId }) => {
    const members = await receiptRoster(ctx, roomId);
    // Members only; the roster is already read, so this costs nothing.
    if (!members.some((m) => m.userId === viewerUserId)) return [];

    // One lens for the whole room instead of a friendship pair-lookup per
    // member, and — more importantly — the same level check every other
    // surface uses. This handler used to carry its own copy of it, which is
    // how the app ended up with two subtly different readings of the same
    // stored value. The privacy-first default for `seen` (missing ⇒ "nobody")
    // now lives in visibility.ts's DEFAULT_LEVEL table, unchanged.
    const lens = await lensFor(ctx, viewerUserId);
    const out: Array<{
      userId: any;
      lastReadAt: number | null;
      lastDeliveredAt: number | null;
      readClock: number | null;
      deliveredClock: number | null;
    }> = [];
    for (const m of members) {
      if (lens.isSelf(m.userId)) {
        out.push({
          userId: m.userId,
          lastReadAt: m.lastReadAt ?? 0,
          lastDeliveredAt: m.lastDeliveredAt ?? 0,
          readClock: m.lastReadClock ?? null,
          deliveredClock: m.lastDeliveredClock ?? null,
        });
        continue;
      }
      // Built from the row's own denormalized `seenVisibility`, never
      // `ctx.db.get(m.userId)` — this query used to read every other
      // member's full `users` document just for this one near-static field,
      // which subscribed it to their `status`/`lastSeen` too and refired it
      // on every presence heartbeat in the room. See schema.ts's
      // `roomMembers.seenVisibility` comment. Still routed through the one
      // real `canSee` check so the gate can't drift from every other surface.
      const subject = { _id: m.userId, visibility: { seen: m.seenVisibility } };
      const shares = lens.canSee(subject, "seen");
      const read = shares ? (m.lastReadAt ?? 0) : null;
      const delivered = shares ? (m.lastDeliveredAt ?? 0) : null;
      if (read === null && delivered === null) continue;
      out.push({
        userId: m.userId,
        lastReadAt: read,
        lastDeliveredAt: delivered,
        // Same gate as the cursors they stamp.
        readClock: shares ? (m.lastReadClock ?? null) : null,
        deliveredClock: shares ? (m.lastDeliveredClock ?? null) : null,
      });
    }
    return out;
  },
});

/**
 * When THIS message reached each member and when they read it — the times the
 * receipts screen shows.
 *
 * A separate query rather than more fields on `getReadState` because that one
 * is the subscription every open room holds, and these logs are a few KB per
 * member that only one screen ever wants. This runs only while that screen is
 * open, and re-fires on the same `roomMembers` patches, so a receipt that
 * lands while it is open still arrives live.
 *
 * WHETHER a message got there is still the cursors' job (`getReadState`).
 * This answers WHEN, and answers null where that is not known — the message
 * reached them before its cursor kept a log, or so long ago the log has moved
 * on. See receiptLog.ts.
 *
 * Same gate as `getReadState`: a member who does not share `seen` with the
 * viewer is omitted, and the viewer's own row is not a receipt and is left out.
 */
export const getReceiptTimes = query({
  identityArg: "viewerUserId" as const,
  args: {
    roomId: v.id("rooms"),
    viewerUserId: v.id("users"),
    createdAt: v.number(),
    // Optional and additive: names the message so a whisper's receipts can be
    // narrowed to its list. Without it the server looks the row up by time.
    messageId: v.optional(v.id("messages")),
  },
  handler: async (ctx, { roomId, viewerUserId, createdAt, messageId }) => {
    const members = await receiptRoster(ctx, roomId);
    // Members only; the roster is already read, so this costs nothing.
    if (!members.some((m) => m.userId === viewerUserId)) return [];
    // Receipts of a whisper are about its list only. The message is the one the
    // caller names, else whatever sits at that exact time (one indexed read).
    // A whisper the viewer is not in has no receipts to show.
    const atTime: any[] =
      messageId !== undefined
        ? [await ctx.db.get(messageId)]
        : await ctx.db
            .query("messages")
            .withIndex("by_room_time", (q: any) =>
              q.eq("roomId", roomId).eq("createdAt", createdAt),
            )
            .take(5);
    for (const m of atTime) {
      if (!m || m.roomId.toString() !== roomId.toString() || !isWhisper(m)) continue;
      if (!canSeeMessage(viewerUserId, m, ctx)) return [];
      // Whisper receipts belong to the author alone, and say only WHO has
      // seen it (from the private read position), never when.
      if (m.userId.toString() !== viewerUserId.toString()) return [];
      const lens0 = await lensFor(ctx, viewerUserId);
      const seenRows: Array<{ userId: any; readAt: number | null; deliveredAt: number | null }> = [];
      for (const uid of whisperAudience(m)) {
        if (uid.toString() === viewerUserId.toString()) continue;
        const [rc, st] = await Promise.all([
          receiptOf(ctx, roomId, uid),
          stateOf(ctx, roomId, uid),
        ]);
        if (!rc || !st) continue;
        if (!lens0.canSee({ _id: uid, visibility: { seen: rc.seenVisibility } }, "seen")) continue;
        seenRows.push({
          userId: uid,
          readAt: (st.readAt ?? 0) >= m.createdAt ? m.createdAt : null,
          deliveredAt: null,
        });
      }
      return seenRows;
    }
    const lens = await lensFor(ctx, viewerUserId);
    const out: Array<{
      userId: any;
      readAt: number | null;
      deliveredAt: number | null;
    }> = [];
    for (const m of members) {
      if (lens.isSelf(m.userId)) continue;
      const subject = { _id: m.userId, visibility: { seen: m.seenVisibility } };
      if (!lens.canSee(subject, "seen")) continue;
      // One range read per cursor actually needed (cursor past the message),
      // only for members the viewer may see (receipts.ts).
      out.push({
        userId: m.userId,
        readAt:
          (m.lastReadAt ?? 0) >= createdAt
            ? await receiptTimeAt(ctx, m, "read", createdAt)
            : null,
        deliveredAt:
          (m.lastDeliveredAt ?? 0) >= createdAt
            ? await receiptTimeAt(ctx, m, "delivered", createdAt)
            : null,
      });
    }
    return out;
  },
});

