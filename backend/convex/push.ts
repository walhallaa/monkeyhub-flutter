import { internalAction, internalQuery } from "./_generated/server";
import { internal } from "./_generated/api";
import { v } from "convex/values";
import type { Id } from "./_generated/dataModel";
import {
  apnsPost,
  fcmPost,
  stringifyValues,
  type ApnsEnv,
} from "./pushTransport";
import {
  decodePushKey,
  sealApnsBody,
  sealFcmData,
} from "./pushSeal";
import { badgeTotalFor } from "./badges";
import { mayReachDevices } from "./deployment";
import { liveSessionDeviceIds } from "./sessionCore";
import { buildPushDevices } from "./userDerivedCore";
import { resolveMute } from "./mute";
import { stateOf } from "./roomState";
import { DELIVERY_MEMBER_LIMIT, e2eeFetchFields, receiptFields } from "./receiptToken";
import { engagedDeviceId } from "./engagement";
import { SERVER_BURST_PLATFORMS } from "./alertBurst";

// Deliberately NOT imported from ./webPush: that module runs in the Node
// runtime (Convex's V8 isolate has no ECDH), and importing it here would drag
// Node into this bundle. It is reached over ctx.runAction instead.
type WebPushSubscription = {
  endpoint: string;
  p256dh: string;
  auth: string;
};

// Alert notifications — everything a person sees on a lock screen. Chat
// messages, guardian approvals, call banners, and the invisible push that
// takes them back down again.
//
// One entry point (`sendAlert`) and three transports, chosen per device:
//   apnsToken → APNs on the `<bundle>` topic
//   fcmToken  → FCM v1, data-only (Android renders it in ChatNotifications.kt)
//   web*      → Web Push, encrypted per RFC 8291 (webPush.ts)
//
// Ringing is NOT here — that is voipPush.ts, on a different token and a
// different topic. The two must never be confused; see `_loadAlertTargets`.

// ────────────────────────── the wire contract ──────────────────────────

export type AlertKind =
  | "message"
  | "approval"
  | "call_invite"
  | "group_call_invite"
  | "dismiss"
  | "daily_games"
  | "friend_moment"
  | "game_result"
  | "huddle";

/**
 * The kinds that are not an unread item and therefore carry no badge.
 *
 * A set rather than a chain of `!==` because it is now four kinds across three
 * transports, and the failure mode of getting one of them wrong is silent: a
 * badge count that includes things the app has no list of, which nothing in
 * the app can then clear. `buildApnsBody` expresses the same rule as an
 * allow-list on the other side (`message`/`approval` only) — the two are
 * complements and must stay so.
 */
const UNBADGED_KINDS: ReadonlySet<AlertKind> = new Set<AlertKind>([
  "daily_games",
  "friend_moment",
  "game_result",
  // A huddle invite is an invitation, not an unread item.
  "huddle",
]);

export type AlertSpec = {
  kind: AlertKind;
  title?: string;
  /**
   * `aps.alert.subtitle` on iOS — a line distinct from both `title` and
   * `body`, e.g. the group's name under the sender's name for a group-room
   * message. Android and web have no equivalent chrome and read the same
   * information back out of `data.roomName`/`data.isGroup` instead (see
   * ChatNotifications.kt / mh-push-sw.js) rather than a separate field.
   */
  subtitle?: string;
  body?: string;
  /**
   * Custom keys, delivered FLAT — as siblings of `aps` on iOS, as FCM `data`
   * on Android, as the JSON body on web. Every consumer reads the same names:
   * AppDelegate.swift, ChatNotifications.kt and mh-push-sw.js. The Dart test
   * `push_payload_contract_test.dart` pins them.
   */
  data: Record<string, string>;
  badge: number;
  /** roomId — APNs `thread-id`, Android group key, web notification group. */
  threadId?: string;
  /** messageId/callId — replaces an already-displayed notification. */
  collapseId?: string;
  /**
   * The push belongs to a secret room. A browser cannot block a screenshot,
   * so the app never opens a secret room there (lib/privacy/app_only.dart),
   * and a web notification must not show what the room would not. Web gets
   * [webSafeSpec]; the apps, which block capture, get the text as before.
   */
  secretRoom?: boolean;
  /**
   * Android notification channel for this alert. Absent = the app's default
   * chat channel. Huddles use their own low-importance "huddles" channel so
   * people can switch them off on their own.
   */
  channelId?: string;
  /**
   * Arrive without a sound, a banner or a lit screen: the recipient is
   * chatting on another of their devices right now (see engagement.ts), so
   * this one has nothing to interrupt them with. Still delivered, so it is
   * waiting in Notification Center / the shade when they pick this device up,
   * and swept as usual once the room is read. Also sent as `data.quiet` so
   * the device-side burst rule does not count it (NotificationService.swift,
   * ChatNotifications.kt): a line read elsewhere is not a line left unheard.
   */
  quiet?: boolean;
  /**
   * The push announces a message of an end-to-end encrypted room: the server
   * has no text, so every device gets a generic localized "New message"
   * (never content, never the `plain` seed). `data` is merged into the
   * envelope's inner payload ONLY for a device that has a push key, so the
   * extension can MLS-decrypt (`ct`, `mlsGroupId`, `epoch`, `e2ee`, or `fetch`
   * when the ct did not fit). Devices without a key never see it. See
   * `e2eeSpecFor`, `apnsWireFor`, `fcmWireFor`.
   */
  e2ee?: { data: Record<string, string> };
};

/**
 * What a web notification says in place of a secret room's message. The
 * same words as the chat list's preview there (`appOnlySecretPreview` in the
 * app's ARB files), in the device's own language.
 */
const SECRET_PREVIEW: Record<string, string> = {
  en: "Open in the app to read",
  tr: "Okumak için uygulamada aç",
  es: "Ábrela en la app para leer",
  fr: "Ouvre l'appli pour lire",
  pt: "Abre na app para ler",
  "pt-br": "Abra no app para ler",
  sv: "Öppna i appen för att läsa",
  ar: "افتح التطبيق للقراءة",
  hi: "पढ़ने के लिए ऐप में खोलें",
  ja: "アプリで開いて読む",
  ko: "앱에서 열어 읽기",
  zh: "在应用中打开阅读",
};

export function secretPreviewFor(tag: string | undefined): string {
  const norm = (tag ?? "en").toLowerCase().replace("_", "-");
  return SECRET_PREVIEW[norm] ?? SECRET_PREVIEW[norm.split("-")[0]] ?? SECRET_PREVIEW.en;
}

/**
 * What a SEALED push shows if the device cannot open its envelope (docs/design/
 * e2ee.html 10.1b): the vendor sees only this. Message kinds say "New message",
 * everything else "New notification". Same locale set as [secretPreviewFor].
 */
const SEALED_FALLBACK: Record<string, { message: string; other: string }> = {
  en: { message: "New message", other: "New notification" },
  tr: { message: "Yeni mesaj", other: "Yeni bildirim" },
  es: { message: "Mensaje nuevo", other: "Notificación nueva" },
  fr: { message: "Nouveau message", other: "Nouvelle notification" },
  pt: { message: "Nova mensagem", other: "Nova notificação" },
  "pt-br": { message: "Nova mensagem", other: "Nova notificação" },
  sv: { message: "Nytt meddelande", other: "Ny avisering" },
  ar: { message: "رسالة جديدة", other: "إشعار جديد" },
  hi: { message: "नया संदेश", other: "नई सूचना" },
  ja: { message: "新しいメッセージ", other: "新しい通知" },
  ko: { message: "새 메시지", other: "새 알림" },
  zh: { message: "新消息", other: "新通知" },
};

/**
 * [spec] as one device may see it. For an E2EE message the body is the
 * generic "New message" in the DEVICE's language and `content`/`plain` are
 * gone, whatever the sender's plaintext path put there; every other spec is
 * returned as is. Idempotent (a retry runs it again), and applied in
 * `alertToDevice` so no transport can skip it.
 */
export function e2eeSpecFor(spec: AlertSpec, d: Pick<AlertDevice, "locale">): AlertSpec {
  if (!spec.e2ee) return spec;
  const generic = sealedFallbackFor(d.locale, "message");
  const { content: _c, plain: _p, ...data } = spec.data;
  return { ...spec, body: generic, data: { ...data, content: generic } };
}

/**
 * The sealed-only keys of an E2EE message push: what the extension needs to
 * MLS-decrypt (`ct`, base64) or, when the ciphertext did not fit an envelope,
 * `fetch: "1"` to read the row instead. Built here so `sendMessagePush` and the
 * tests share one definition of the wire keys.
 */
export function e2eeAlertData(e2ee: {
  mlsGroupId: string;
  epoch: number;
  ct?: string;
}): NonNullable<AlertSpec["e2ee"]> {
  return {
    data: {
      e2ee: "1",
      mlsGroupId: e2ee.mlsGroupId,
      epoch: String(e2ee.epoch),
      ...(e2ee.ct !== undefined ? { ct: e2ee.ct } : { fetch: "1" }),
    },
  };
}

export function sealedFallbackFor(
  tag: string | undefined,
  kind: AlertKind | "message" | "other" | string,
): string {
  const norm = (tag ?? "en").toLowerCase().replace("_", "-");
  const row =
    SEALED_FALLBACK[norm] ?? SEALED_FALLBACK[norm.split("-")[0]] ?? SEALED_FALLBACK.en;
  return kind === "message" ? row.message : row.other;
}

/**
 * [spec] with every word of the room's content taken out: the body becomes
 * [secretPreviewFor], and the `data` keys that carry the message (`content`,
 * and `plain`, which would let a client seed a bubble from the push) are
 * dropped. Who sent it, which room, and the routing keys stay, so the tap
 * still lands on the room, where the app explains itself.
 */
export function webSafeSpec(spec: AlertSpec, locale: string | undefined): AlertSpec {
  if (!spec.secretRoom) return spec;
  const { content: _c, plain: _p, body: _b, ...data } = spec.data;
  return { ...spec, body: secretPreviewFor(locale), data };
}

/**
 * How long the transport should keep trying, per kind.
 *
 * A chat notification is worth a day. A ring is worth as long as the phone is
 * still ringing and not one second more — a call banner that lands after the
 * call ended is worse than no banner. The dismiss push gets an hour because it
 * is chasing a device that may simply be asleep.
 */
const KIND_TTL_SECONDS: Record<AlertKind, number> = {
  message: 86400,
  approval: 86400,
  call_invite: 45,
  group_call_invite: 60,
  dismiss: 3600,
  // Three hours, and short on purpose. This one is sent because it is
  // lunchtime where the person is standing; a phone that was off all afternoon
  // should get nothing when it wakes rather than a reminder about a moment
  // that has passed. Unlike a chat message, nothing is lost by dropping it —
  // there is another one tomorrow.
  daily_games: 10800,
  // Exactly as long as the thing it announces is on the board. A moment drops
  // off friends' boards after 24h (`feed.ts` VISIBLE_MS), so a push that
  // outlived that would be tappable straight into an empty screen — the one
  // outcome worse than not being told at all.
  friend_moment: 86400,
  // The rest of the day, near enough. A daily game's standings reset at the
  // player's local midnight, and a result that lands tomorrow is a boast about
  // a board nobody can still be beaten on.
  game_result: 43200,
  // A "hanging out" invite is stale within the hour; the push is withdrawn
  // when the huddle ends, and one that lands after that is worse than none.
  huddle: 3600,
};

// APNs and FCM both cap a payload at 4096 bytes and Web Push has less than
// that after encryption framing. `messages.send` does not bound its preview
// (a filename or a long paste can be arbitrary), so clamp here rather than
// discover it as a 400 PayloadTooLarge — which, misclassified, would look
// like a dead token.
const TITLE_MAX = 64;
const BODY_MAX = 200;

function clamp(s: string, max: number): string {
  return s.length <= max ? s : `${s.slice(0, max - 1)}…`;
}

/**
 * The iOS payload: `aps` plus our flat custom keys.
 *
 * Pure and ctx-free so it can be unit-tested, and so the shape is readable in
 * one place instead of being assembled across a send loop.
 */
export function buildApnsBody(spec: AlertSpec): Record<string, unknown> {
  if (spec.kind === "dismiss") {
    // Carries a badge, and that is load-bearing rather than incidental.
    //
    // A payload with ONLY content-available is a pure background push: the
    // most aggressively throttled class iOS has, undelivered entirely to a
    // force-quit app, and "delivered at a time of the system's choosing"
    // otherwise. This push is the only thing that takes a deleted message's
    // banner off a lock screen, so throttling it is throttling the feature.
    //
    // A badge makes it a legitimate `alert`-type push instead — prompt and
    // reliable — while still displaying nothing at all, because there is no
    // alert or sound key. That is exactly what the previous push vendor sent
    // (ios_badgeType: "SetTo"), and why this used to work.
    //
    // content-available stays so didReceiveRemoteNotification still runs and
    // can do the removal. The badge is duplicated as a data key for Android
    // and web, which have no `aps`.
    return {
      aps: { "content-available": 1, badge: spec.badge },
      ...spec.data,
      badge: String(spec.badge),
    };
  }
  const alert: Record<string, string> = {
    title: clamp(spec.title ?? "", TITLE_MAX),
    body: clamp(spec.body ?? "", BODY_MAX),
  };
  // The group name for a group-room message, e.g. "SenderName" (title) over
  // "Group Name" (subtitle) over the message (body) — mirrors how
  // WhatsApp/Telegram/iMessage separate who's talking from where. Absent for
  // a DM, where the room has no name of its own to show.
  if (spec.subtitle) {
    alert.subtitle = clamp(spec.subtitle, TITLE_MAX);
  }
  const aps: Record<string, unknown> = { alert };
  if (spec.kind === "huddle") {
    // An invitation, never a summons: no sound, no screen wake. It waits in
    // Notification Center.
    aps["interruption-level"] = "passive";
  } else if (spec.quiet) {
    // No `sound` key at all, and passive: lands in Notification Center
    // without lighting the screen. See `AlertSpec.quiet`.
    aps["interruption-level"] = "passive";
  } else {
    aps.sound = "default";
  }
  // An incoming call is not an unread item — badging it would leave the count
  // wrong the moment the call is answered, with nothing to correct it.
  if (spec.kind === "message" || spec.kind === "approval") {
    aps.badge = spec.badge;
  }
  if (spec.threadId) aps["thread-id"] = spec.threadId;
  if (spec.kind === "message") {
    aps.category = "CHAT_MESSAGE";
  } else if (spec.kind === "call_invite" || spec.kind === "group_call_invite") {
    aps.category = "CALL_INVITE";
    // Breaks through Focus. Requires the
    // com.apple.developer.usernotifications.time-sensitive entitlement — with
    // it missing this is silently ignored, no error and no log, and the banner
    // just gets swallowed. See ios/Runner/*.entitlements.
    aps["interruption-level"] = "time-sensitive";
  }
  // Wakes the Notification Service Extension — see
  // ios/NotificationService/NotificationService.swift. It does two jobs now:
  // swaps the app icon for the sender's face, and writes the message into the
  // App Group inbox so the room can open already showing it.
  //
  // It used to be set ONLY when there was a face to draw, on the grounds that
  // `mutable-content` launches a second process before anything is shown and
  // spending that on a sender with no avatar bought a notification identical
  // to the one that would have rendered anyway. That reasoning was right and
  // is now out of date: for a chat message the launch also buys the seed, and
  // the seed is worth far more than the face — it is the difference between
  // tapping a notification into a room that is already showing the message and
  // tapping into one that has to go and ask for it. The face remains the only
  // reason for every OTHER kind.
  //
  // `spec.data` is the MERGED map (see `sendAlert`, which spreads the per-user
  // override over the shared data), so a recipient whose view of the sender's
  // `visibility.avatar` hides it has no `senderAvatarUrl` here — and for a
  // non-message kind still never pays for the launch. The privacy gate and the
  // battery gate remain the same line for those.
  if (spec.kind === "message" || spec.data.senderAvatarUrl) {
    aps["mutable-content"] = 1;
  }
  return { aps, ...spec.data, ...(spec.quiet ? { quiet: "true" } : {}) };
}

/**
 * The Android payload. Data-only, always.
 *
 * A `notification` block would make Android render the notification itself and
 * skip `onMessageReceived` entirely while the app is backgrounded — which
 * forfeits tag collapse, group summaries, per-room dismissal and active-room
 * suppression. Owning the render is the whole point.
 */
export function buildFcmMessage(
  spec: AlertSpec,
  token: string,
): Record<string, unknown> {
  const data: Record<string, string> = {
    ...spec.data,
    // Omitted for the nudge and the two friend-activity kinds, none of which
    // is an unread item with a count of its own to report. iOS already skips
    // them (see `buildApnsBody`); sending a number here would make the two
    // platforms disagree about what they mean, for a key neither renders on
    // one.
    ...(UNBADGED_KINDS.has(spec.kind) ? {} : { badge: String(spec.badge) }),
  };
  if (spec.title) data.title = clamp(spec.title, TITLE_MAX);
  if (spec.body) data.body = clamp(spec.body, BODY_MAX);
  if (spec.threadId) data.threadId = spec.threadId;
  if (spec.collapseId) data.collapseId = spec.collapseId;
  if (spec.quiet) data.quiet = "true";
  if (spec.channelId) data.channelId = spec.channelId;
  return {
    token,
    data,
    android: {
      priority:
        spec.kind === "dismiss" || spec.kind === "huddle" ? "normal" : "high",
      ttl: `${KIND_TTL_SECONDS[spec.kind]}s`,
      // Deliberately NO collapse_key. FCM's collapse discards an UNDELIVERED
      // message, which for chat means silently losing messages — it is not
      // the same thing as APNs collapse-id, which replaces a DISPLAYED
      // notification. Android collapse is done client-side via the tag.
    },
  };
}

/** The web payload — plain JSON; the service worker owns the render. */
export function buildWebPushPayload(spec: AlertSpec): Record<string, string> {
  const out: Record<string, string> = {
    ...spec.data,
    ...(UNBADGED_KINDS.has(spec.kind) ? {} : { badge: String(spec.badge) }),
  };
  if (spec.title) out.title = clamp(spec.title, TITLE_MAX);
  if (spec.body) out.body = clamp(spec.body, BODY_MAX);
  if (spec.threadId) out.threadId = spec.threadId;
  if (spec.collapseId) out.collapseId = spec.collapseId;
  if (spec.quiet) out.quiet = "true";
  if (spec.channelId) out.channelId = spec.channelId;
  return out;
}

// ────────────────────────── target loading ──────────────────────────

type AlertDevice = {
  deviceRowId: Id<"userDevices">;
  deviceId: string;
  platform: string;
  apnsToken?: string;
  apnsEnv?: ApnsEnv;
  apnsBundle?: string;
  /** base64url push key; present = seal everything for this device. */
  pushKey?: string;
  fcmToken?: string;
  web?: WebPushSubscription;
  /**
   * The language this device's app is running in — see the `locale` column on
   * `userDevices`. Read only by senders that compose their own copy
   * (`dailyNudge.ts`); a chat notification's text is a person's message and is
   * not ours to translate.
   */
  locale?: string;
  /** This device's build draws whispers (its live session says so). */
  whisperReady?: boolean;
};

type AlertTarget = {
  userId: Id<"users">;
  devices: AlertDevice[];
  badge: number;
  lastReadAt: number;
  /** Room mute, resolved at query time. False whenever there is no room. */
  mutesNotifications: boolean;
  /** The room is a secret room — see `AlertSpec.secretRoom`. */
  secretRoom: boolean;
  /**
   * The device this recipient is chatting on right now, when asked for and
   * when there is one. Every OTHER device gets the push quietly; see
   * `AlertSpec.quiet` and engagement.ts.
   */
  engagedDeviceId: string | null;
};

/**
 * The devices a push may reach for [userId]: pushEnabled, holding a credential,
 * and with a live session on that handset (see [liveSessionDeviceIds] for why a
 * `userDevices` row alone is no evidence of a signed-in account).
 *
 * One read of the derived `userPushState` row, kept current by the
 * `userDevices`/`sessions` write hooks. A user with no row yet gets the full
 * computation (all devices + all sessions) until the backfill reaches them.
 */
async function alertDevicesFor(ctx: any, userId: Id<"users">): Promise<AlertDevice[]> {
  const row = await ctx.db
    .query("userPushState")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .first();
  if (row) {
    // Belt and braces on the one field where stale means a privacy failure: a
    // signed-out phone must never get a banner, even if some write reached
    // `sessions` without passing the hook (a dashboard edit, an import). The
    // live-sessions index range is the handful of signed-in devices, not the
    // user's whole session history.
    const live = await ctx.db
      .query("sessions")
      .withIndex("by_user_live_seen", (q: any) =>
        q.eq("userId", userId).eq("revokedAt", undefined),
      )
      .take(50);
    const liveIds = new Set<string>(live.map((s: any) => s.deviceId));
    return withWhisperReady(
      (row.devices as AlertDevice[]).filter((d) => liveIds.has(d.deviceId)),
      live,
    );
  }
  const rows = await ctx.db
    .query("userDevices")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .collect();
  const live = await liveSessionDeviceIds(ctx, userId);
  const sessions = await ctx.db
    .query("sessions")
    .withIndex("by_user_live_seen", (q: any) =>
      q.eq("userId", userId).eq("revokedAt", undefined),
    )
    .take(50);
  return withWhisperReady(buildPushDevices(rows, live) as AlertDevice[], sessions);
}

/**
 * Mark each device whose live session says its build draws whispers (see
 * `sessions.whisperReady`). The sessions are the ones already read above, so
 * this costs nothing; [sendAlert] drops the rest for a whisper's push.
 */
function withWhisperReady(devices: AlertDevice[], liveSessions: any[]): AlertDevice[] {
  const ready = new Set<string>(
    liveSessions.filter((s: any) => s.whisperReady === true).map((s: any) => s.deviceId),
  );
  return devices.map((d) => ({ ...d, whisperReady: ready.has(d.deviceId) }));
}

/**
 * Everything the fan-out needs for one batch of recipients, in one query:
 * their push-capable devices, their absolute badge total, and — when the push
 * belongs to a room — their read cursor.
 *
 * The read cursor is what replaced the old `pushReceipts` race arbitration.
 * That machinery sent the push, then raced to cancel it if the recipient had
 * read the room in the meantime; this simply doesn't send.
 *
 * NOTE: `voipToken` is deliberately absent from the returned shape, not merely
 * unused. It is a PushKit token on the `<bundle>.voip` topic; sending it as an
 * alert gets 400 DeviceTokenNotForTopic, and the dead-token sweep would then
 * clear it — silently stopping that phone from ringing, with a symptom that
 * points nowhere near notifications. Not projecting it makes that unwritable.
 */
export const _loadAlertTargets = internalQuery({
  args: {
    userIds: v.array(v.id("users")),
    roomId: v.optional(v.id("rooms")),
    /** Resolve `engagedDeviceId`. One indexed read per recipient. */
    withEngagement: v.optional(v.boolean()),
  },
  handler: async (
    ctx,
    { userIds, roomId, withEngagement },
  ): Promise<AlertTarget[]> => {
    const out: AlertTarget[] = [];
    const now = Date.now();
    // One read for the whole batch. Decided here, at the choke point, rather
    // than by each sender, so no push that names a room (a message, a
    // reaction, a mention, anything added later) can forget it.
    const secretRoom = roomId
      ? (await ctx.db.get(roomId))?.type === "secret"
      : false;
    for (const userId of userIds) {
      const devices = await alertDevicesFor(ctx, userId);
      const { total } = await badgeTotalFor(ctx, userId);
      let lastReadAt = 0;
      let mutesNotifications = false;
      if (roomId) {
        // The private state row owns the read position and the mute: one
        // read serves the "already read" check and the mute gate.
        const st = await stateOf(ctx, roomId, userId);
        lastReadAt = st?.readAt ?? 0;
        mutesNotifications = resolveMute(st, Date.now()).notifications;
      }
      out.push({
        userId,
        devices,
        badge: total,
        lastReadAt,
        mutesNotifications,
        secretRoom,
        // Skipped for a single device: there is no "other" to quiet.
        engagedDeviceId:
          withEngagement && devices.length > 0
            ? await engagedDeviceId(ctx, userId, now)
            : null,
      });
    }
    return out;
  },
});

// ────────────────────────── fan-out ──────────────────────────

export const sendAlert = internalAction({
  args: {
    userIds: v.array(v.id("users")),
    kind: v.union(
      v.literal("message"),
      v.literal("approval"),
      v.literal("call_invite"),
      v.literal("group_call_invite"),
      v.literal("dismiss"),
      v.literal("huddle"),
    ),
    title: v.optional(v.string()),
    /** See `AlertSpec.subtitle` — iOS only; Android/web read `data` instead. */
    subtitle: v.optional(v.string()),
    body: v.optional(v.string()),
    /** Flat custom keys; values are stringified for FCM's benefit. */
    data: v.optional(v.any()),
    roomId: v.optional(v.id("rooms")),
    collapseId: v.optional(v.string()),
    /**
     * When set, a recipient whose read cursor is at or past this instant is
     * skipped — they opened the room while this push was being assembled.
     */
    sentAt: v.optional(v.number()),
    /** userId → { title?, body?, data? } overrides. Used for @mentions. */
    perUser: v.optional(v.any()),
    /**
     * The message is mid-burst in its room; this is the previous message's
     * time. Devices that cannot run the burst rule themselves
     * (`SERVER_BURST_PLATFORMS`) get it quietly, unless the recipient was
     * mentioned or has read since then — a reply to someone who caught up is
     * a new start for them. See alertBurst.ts.
     */
    burstSince: v.optional(v.number()),
    /** Treat the room as private for this push (web shows no text). Vanishing messages. */
    privatePreview: v.optional(v.boolean()),
    /** Android notification channel; see `AlertSpec.channelId`. */
    channelId: v.optional(v.string()),
    /** An E2EE message: see `AlertSpec.e2ee`. */
    e2ee: v.optional(v.object({ data: v.record(v.string(), v.string()) })),
    /**
     * About a whisper without being one (a reaction to it): reach only devices
     * whose build draws whispers, without the whisper banner styling.
     */
    whisperOnly: v.optional(v.boolean()),
  },
  returns: v.null(),
  handler: async (ctx, a) => {
    if (a.userIds.length === 0) return null;
    // The standby deployment holds live push credentials and must not use
    // them; see deployment.ts. Checked at the three actions that own the
    // wire rather than inside `alertToDevice`, so the cost is one indexed
    // read per fan-out and not one per handset.
    if (!(await mayReachDevices(ctx, `sendAlert(${a.kind})`))) return null;
    const targets: AlertTarget[] = await ctx.runQuery(
      internal.push._loadAlertTargets,
      {
        userIds: a.userIds,
        roomId: a.roomId,
        // Chat messages only. A ring must ring everywhere (the person may be
        // reaching for a different device to answer), and an approval is not
        // part of the conversation being had on the engaged device.
        withEngagement: a.kind === "message",
      },
    );
    await Promise.allSettled(
      targets.map(async (t) => {
        if (a.sentAt !== undefined && t.lastReadAt >= a.sentAt) {
          return;
        }
        // The mute, enforced at the last possible moment before bytes leave
        // the building. `notifications.sendMessagePush` has already dropped
        // these recipients from its own list; this is the choke point that
        // makes that impossible to get wrong from a future caller, and it
        // costs one boolean because `_loadAlertTargets` had the row anyway.
        //
        // `kind === "message"` and nothing else, on purpose. `call_invite` and
        // `group_call_invite` both carry a roomId (see calls.ts / groupCalls.ts),
        // so a looser test would stop a muted room's phone from ringing — which
        // is not what anybody means by muting a chat, and is the kind of bug
        // that gets noticed as "the app doesn't ring any more". `dismiss` is
        // exempt for the opposite reason: it is silent by construction and its
        // entire job is correcting a badge, including for the muted.
        if (a.kind === "message" && t.mutesNotifications) return;
        if (t.devices.length === 0) return;
        const over = (a.perUser ?? {})[t.userId.toString()] ?? {};
        const spec: AlertSpec = {
          kind: a.kind,
          title: over.title ?? a.title,
          subtitle: over.subtitle ?? a.subtitle,
          body: over.body ?? a.body,
          data: stringifyValues({ ...(a.data ?? {}), ...(over.data ?? {}) }),
          badge: t.badge,
          threadId: a.roomId?.toString(),
          collapseId: a.collapseId,
          ...(t.secretRoom || a.privatePreview ? { secretRoom: true } : {}),
          ...(a.channelId ? { channelId: a.channelId } : {}),
          ...(a.e2ee ? { e2ee: a.e2ee } : {}),
        };
        // The delivery proof this recipient's phone posts back on arrival —
        // the second tick without the app having to be opened. Per recipient
        // because it is signed over who they are. See receiptToken.ts.
        // Not in rooms past DELIVERY_MEMBER_LIMIT (recipients are everyone but
        // the sender): the extension would otherwise report delivery where the
        // app deliberately doesn't, and `advanceDelivered` no longer reads the
        // room to refuse it.
        if (
          a.kind === "message" &&
          a.roomId &&
          spec.data.createdAt &&
          a.userIds.length < DELIVERY_MEMBER_LIMIT
        ) {
          const proof = await receiptFields(
            a.roomId.toString(),
            t.userId.toString(),
            spec.data.createdAt,
          );
          if (proof) Object.assign(spec.data, proof);
        }
        // An E2EE message may lose its inline `ct` to the sealed envelope's
        // size cap (`pushSeal.fitInner`), so every recipient's sealed part
        // carries a proof for `/e2ee/fetch`. Sealed-only: never in `spec.data`.
        if (spec.e2ee && a.kind === "message" && spec.data.messageId) {
          const fp = await e2eeFetchFields(spec.data.messageId, t.userId.toString());
          if (fp) spec.e2ee = { data: { ...spec.e2ee.data, ...fp } };
        }
        // Per device rather than per recipient: someone with a phone and a
        // laptop gets both, each with its own transport and its own failure.
        // The device they are chatting on gets it as composed; the rest get
        // it quietly. See `AlertSpec.quiet`.
        const engaged = t.engagedDeviceId;
        const burstQuiet =
          a.kind === "message" &&
          a.burstSince !== undefined &&
          spec.data.mention !== "true" &&
          t.lastReadAt < a.burstSince;
        // A whisper's banner only reaches devices whose build can draw it: on
        // an old Mac or phone the whisper does not exist, so neither does its
        // notification (it shows up there once that device updates).
        const isWhisperPush = a.whisperOnly === true || spec.data.whisper === "1";
        const devices = isWhisperPush ? t.devices.filter((d) => d.whisperReady === true) : t.devices;
        await Promise.allSettled(
          devices.map((d) =>
            alertToDevice(
              ctx,
              t.userId,
              d,
              (engaged !== null && d.deviceId !== engaged) ||
                (burstQuiet && SERVER_BURST_PLATFORMS.has(d.platform))
                ? { ...spec, quiet: true }
                : spec,
            ),
          ),
        );
      }),
    );
    return null;
  },
});

/**
 * The same fan-out, addressed to DEVICES rather than to people.
 *
 * `sendAlert` above composes one payload per recipient and copies it to every
 * screen they own, which is right for a chat message: the text is the sender's
 * and it reads the same everywhere. The daily nudge is the opposite case —
 * every word of it is ours, and the language it should be written in is a
 * property of the handset, not of the account (see `userDevices.locale`). A
 * shared family phone in Turkish and its owner's laptop in English are both
 * correct at once.
 *
 * So the caller resolves copy per device and hands the finished specs over.
 * Everything below the composition step — transport selection, the three error
 * classes, dead-credential clearing, the single retry — is `alertToDevice`,
 * unchanged and shared, which is the whole reason this lives here rather than
 * growing a second sender inside dailyNudge.ts.
 *
 * There is no room, so there is no mute to resolve and no read cursor to race:
 * the caller's own audience query is the entire gate. `pushEnabled` is the one
 * exception, and it is applied there too — a device that has opted out of push
 * must not be reachable from any sender in this file.
 */
export const sendAlertToDevices = internalAction({
  args: {
    /** `{ userId, device, spec }` triples — see `AlertDevice`/`AlertSpec`. */
    targets: v.array(v.any()),
  },
  returns: v.null(),
  handler: async (ctx, { targets }) => {
    if (targets.length === 0) return null;
    if (!(await mayReachDevices(ctx, "sendAlertToDevices"))) return null;
    await Promise.allSettled(
      targets.map((t: any) =>
        alertToDevice(
          ctx,
          t.userId as Id<"users">,
          t.device as AlertDevice,
          t.spec as AlertSpec,
        ),
      ),
    );
    return null;
  },
});

const TRANSIENT_RETRY_DELAY_MS = 2000;

// Re-attempts one device after a transient (429/5xx) failure. Scheduled once
// with isRetry so it cannot loop.
export const retryAlertToDevice = internalAction({
  args: { userId: v.id("users"), device: v.any(), spec: v.any() },
  returns: v.null(),
  handler: async (ctx, { userId, device, spec }) => {
    // A retry is scheduled two seconds out, which is long enough for a
    // failover to have moved traffic to the other box in between.
    if (!(await mayReachDevices(ctx, "retryAlertToDevice"))) return null;
    await alertToDevice(ctx, userId, device as AlertDevice, spec as AlertSpec, {
      isRetry: true,
    });
    return null;
  },
});

/**
 * The APNs body and `apns-collapse-id` for [spec] on [d].
 *
 * The seal decision lives in these two functions, and `alertToDevice` (the one
 * place every alert kind funnels through) is their only caller, so no kind can
 * skip it. A device that registered a push key gets the vendor-visible payload
 * from pushSeal.ts and nothing else; no key = today's payload. See
 * docs/design/e2ee.html 10.1b.
 */
export async function apnsWireFor(
  spec: AlertSpec,
  d: Pick<AlertDevice, "pushKey" | "locale">,
): Promise<{ body: Record<string, unknown>; collapseId: string | undefined }> {
  const plain = buildApnsBody(spec);
  const key = decodePushKey(d.pushKey);
  if (!key) return { body: plain, collapseId: spec.collapseId };
  const sealed = await sealApnsBody({ ...plain, ...(spec.e2ee?.data ?? {}) }, key, {
    fallbackBody: sealedFallbackFor(d.locale, spec.kind),
    threadId: spec.threadId,
    collapseId: spec.collapseId,
  });
  return { body: sealed.body, collapseId: sealed.collapseHeader };
}

/** The FCM `message` for [spec] on [d]: `data` is `{e}` when the device has a key. */
export async function fcmWireFor(
  spec: AlertSpec,
  token: string,
  d: Pick<AlertDevice, "pushKey">,
): Promise<Record<string, unknown>> {
  const msg = buildFcmMessage(spec, token);
  const key = decodePushKey(d.pushKey);
  if (!key) return msg;
  const silent = spec.kind === "dismiss";
  return {
    ...msg,
    data: await sealFcmData(
      { ...(msg.data as Record<string, string>), ...(spec.e2ee?.data ?? {}) },
      key,
      silent,
    ),
  };
}

/**
 * Deliver one spec to one device over whichever transports it holds.
 *
 * Mirrors `voipPush.pushToDevice`: three error classes, three responses —
 * clear the dead credential, shout about a misconfiguration without touching
 * the credential, or retry once after a blip.
 */
async function alertToDevice(
  ctx: any,
  userId: Id<"users">,
  d: AlertDevice,
  specIn: AlertSpec,
  opts: { isRetry?: boolean } = {},
): Promise<void> {
  const spec = e2eeSpecFor(specIn, d);
  let scheduledRetry = false;
  const scheduleRetry = async () => {
    if (opts.isRetry || scheduledRetry) return;
    scheduledRetry = true;
    await ctx.scheduler.runAfter(
      TRANSIENT_RETRY_DELAY_MS,
      internal.push.retryAlertToDevice,
      { userId, device: d, spec },
    );
  };
  const ttl = KIND_TTL_SECONDS[spec.kind];

  if (d.apnsToken) {
    try {
      const wire = await apnsWireFor(spec, d);
      await apnsPost(ctx, {
        token: d.apnsToken,
        env: d.apnsEnv,
        bundle: d.apnsBundle,
        topicSuffix: "",
        // Every kind is an `alert` push, including the invisible dismiss —
        // see buildApnsBody on why that one carries a badge. `background` at
        // priority 5 is the throttled path, and a dismissal nobody receives
        // is a message whose banner outlives it.
        pushType: "alert",
        priority: "10",
        expiration: Math.floor(Date.now() / 1000) + ttl,
        collapseId: wire.collapseId,
        body: wire.body,
      });
      console.log(`sendAlert: APNs OK device=${d.deviceId} kind=${spec.kind}`);
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      console.error(`sendAlert: APNs failed device=${d.deviceId}: ${msg}`);
      if (msg.startsWith("APNS_BAD_TOKEN")) {
        await ctx.runMutation(
          internal.voipTokens.clearApnsTokenForDeviceInternal,
          { deviceRowId: d.deviceRowId },
        );
        console.warn(
          `sendAlert: cleared apnsToken device=${d.deviceId} after ${msg}`,
        );
      } else if (msg.startsWith("APNS_MISCONFIG")) {
        // A wrong topic or a bad key fails EVERY device, so this must be loud
        // and must never be answered by deleting tokens.
        console.error(
          `ALERT_PUSH_MISCONFIG: APNs cannot send — fix deployment env. ${msg}`,
        );
      } else if (msg.startsWith("APNS_TRANSIENT")) {
        await scheduleRetry();
      }
    }
  }

  if (d.fcmToken) {
    try {
      await fcmPost(ctx, await fcmWireFor(spec, d.fcmToken, d));
      console.log(`sendAlert: FCM OK device=${d.deviceId} kind=${spec.kind}`);
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      console.error(`sendAlert: FCM failed device=${d.deviceId}: ${msg}`);
      if (msg.startsWith("FCM_BAD_TOKEN")) {
        await ctx.runMutation(
          internal.voipTokens.clearFcmTokenForDeviceInternal,
          { deviceRowId: d.deviceRowId },
        );
        console.warn(
          `sendAlert: cleared fcmToken device=${d.deviceId} after ${msg}`,
        );
      } else if (msg.startsWith("FCM_MISCONFIG")) {
        console.error(
          `ALERT_PUSH_MISCONFIG: FCM cannot send — fix deployment env. ${msg}`,
        );
      } else if (msg.startsWith("FCM_TRANSIENT")) {
        await scheduleRetry();
      }
    }
  }

  // Web gets everything EXCEPT the silent dismiss. Chrome enforces
  // `userVisibleOnly: true` on the subscription: a push that shows no
  // notification spends a hidden budget and, once it runs out, Chrome
  // displays its own "this site was updated in the background" banner — worse
  // than the stale notification we were trying to clear. The page reconciles
  // its own notifications on focus instead (see web/mh-push-sw.js).
  if (d.web && spec.kind !== "dismiss") {
    // Returns a result instead of throwing: an error crossing a runtime
    // boundary arrives wrapped, and the three-class prefix branched on below
    // would no longer be at the start of the message.
    const res: { ok: boolean; error?: string } = await ctx.runAction(
      internal.webPush.sendOne,
      {
        endpoint: d.web.endpoint,
        p256dh: d.web.p256dh,
        auth: d.web.auth,
        payload: buildWebPushPayload(webSafeSpec(spec, d.locale)),
        ttlSeconds: ttl,
        // Everything that reaches here is user-visible by definition, which
        // is also what `userVisibleOnly` obliges us to deliver promptly.
        urgency: "high",
        topic: spec.collapseId,
      },
    );
    if (res.ok) {
      console.log(
        `sendAlert: WebPush OK device=${d.deviceId} kind=${spec.kind}`,
      );
    } else {
      const msg = res.error ?? "unknown";
      console.error(`sendAlert: WebPush failed device=${d.deviceId}: ${msg}`);
      if (msg.startsWith("WEBPUSH_BAD_TOKEN")) {
        await ctx.runMutation(
          internal.voipTokens.clearWebPushForDeviceInternal,
          { deviceRowId: d.deviceRowId },
        );
        console.warn(
          `sendAlert: cleared web subscription device=${d.deviceId} after ${msg}`,
        );
      } else if (msg.startsWith("WEBPUSH_MISCONFIG")) {
        console.error(
          `ALERT_PUSH_MISCONFIG: Web Push cannot send — check VAPID env. ${msg}`,
        );
      } else if (msg.startsWith("WEBPUSH_TRANSIENT")) {
        await scheduleRetry();
      }
    }
  }
}

// ────────────────────────── operational visibility ──────────────────────────

/**
 * How much of the active user base this deployment can actually reach.
 *
 * Worth watching after the OneSignal cutover, because there is no fallback: a
 * user is reachable only once their updated client has registered a token.
 * `iosVoipOnly` is the rollout curve — a live iOS device holding a PushKit
 * token but no alert token is still running the old build.
 *
 *   npx convex run push:coverageReport '{"sinceDays":30}'
 */
export const coverageReport = internalQuery({
  args: { sinceDays: v.optional(v.number()) },
  handler: async (ctx, { sinceDays }) => {
    const cutoff = Date.now() - (sinceDays ?? 30) * 86_400_000;
    // Bounded so this can't outgrow a query's read limit as the table grows.
    const rows = await ctx.db
      .query("userDevices")
      .withIndex("by_last_seen", (q) => q.gt("lastSeenAt", cutoff))
      .take(5000);
    const byUser = new Map<string, boolean>();
    for (const r of rows) {
      const k = r.userId.toString();
      const reachable = !!(r.apnsToken || r.fcmToken || r.webEndpoint);
      byUser.set(k, (byUser.get(k) ?? false) || reachable);
    }
    const covered = [...byUser.values()].filter(Boolean).length;
    return {
      devices: {
        total: rows.length,
        withApns: rows.filter((r) => r.apnsToken).length,
        withFcm: rows.filter((r) => r.fcmToken).length,
        withWeb: rows.filter((r) => r.webEndpoint).length,
        iosVoipOnly: rows.filter(
          (r) => r.platform === "ios" && r.voipToken && !r.apnsToken,
        ).length,
        optedOut: rows.filter((r) => r.pushEnabled === false).length,
      },
      users: { total: byUser.size, covered },
      coveragePct: byUser.size
        ? Math.round((100 * covered) / byUser.size)
        : 0,
      truncated: rows.length === 5000,
    };
  },
});
