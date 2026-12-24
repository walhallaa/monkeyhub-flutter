import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";
import { postingPresetValidator } from "./roomPolicy";

/**
 * One GIF or sticker, as a user's recents and favourites remember it.
 *
 * A snapshot, not a reference: it carries everything needed to draw the tile
 * and to send it again, so the picker's RECENT row costs no lookups. `kind` is
 * the message type it sends as ("gif" | "sticker"); `source` is where the art
 * lives ("klipy" | "pack"), with the KLIPY fields or the pack fields filled in
 * accordingly.
 */
export const expressionRef = v.object({
  kind: v.string(),
  source: v.string(),
  stickerId: v.optional(v.id("stickers")),
  storageId: v.optional(v.id("_storage")),
  format: v.optional(v.string()),
  url: v.optional(v.string()),
  previewUrl: v.optional(v.string()),
  ref: v.optional(v.string()),
  width: v.optional(v.number()),
  height: v.optional(v.number()),
  title: v.optional(v.string()),
});

export default defineSchema({
  users: defineTable({
    username: v.string(),
    name: v.optional(v.string()),
    passwordHash: v.string(),
    recoveryKeyHash: v.optional(v.string()),
    createdAt: v.number(),
    // `status` / `lastSeen` lived here until presence moved to `presence`
    // (stripped everywhere by presenceMigrations.stripUsersPresence).
    email: v.optional(v.string()),
    avatarStorageId: v.optional(v.id("_storage")),
    // Tombstone: set by `deletionCore.startUserDeletion`. From then on the
    // account is gone for every reader (`requireSession` refuses it, the row is
    // scrubbed) while the id keeps resolving until `deletions` has swept the
    // rest. Not indexed: it is checked on rows already in hand.
    deletingAt: v.optional(v.number()),
    // When the handle was last changed. Absent on every account still using the
    // name it signed up with, which is why it is optional rather than
    // backfilled — "never renamed" and "renamed long ago" want the same answer
    // from the cooldown, and that is what a missing value already gives.
    //
    // Read only by `users.applyUsernameChange`, which is the single place the
    // handle can change at all. Not indexed: it is looked up by `_id`, never
    // ranged over.
    usernameChangedAt: v.optional(v.number()),
    // The local day key ("2026-08-21") this account was last sent the daily
    // "you haven't played today" nudge for.
    //
    // This IS the once-a-day guarantee, and it is a claim rather than a log:
    // `dailyNudge.claimNudges` reads and writes it in one mutation, so a
    // second cron tick — a retry, a deploy that overlapped one, or simply a
    // person carrying two devices in two time zones whose local noons both
    // come round — finds the day already claimed and sends nothing. Absent on
    // every account that has not been nudged since this shipped, which reads
    // correctly as "not today".
    lastNudgedDayKey: v.optional(v.string()),
    // `deviceTokens` used to sit here: raw APNs tokens from before the
    // per-device `userDevices` registry existed. Stripped from every row by
    // `migrations.stripDeviceTokens` and removed 2026-08-08. Convex rejects a
    // schema that omits a field still present on disk, which is why deleting
    // one is a deploy → migrate → deploy sequence rather than an edit.
    // PushKit VoIP token (iOS) — a DIFFERENT token from the regular APNs
    // alert token, on the `<bundle>.voip` topic rather than `<bundle>`. Used
    // to wake the app for CallKit ringing when killed.
    voipToken: v.optional(v.string()),
    // FCM token (Android) — used to send data-only high-priority pushes that
    // wake a killed app for the native ConnectionService ringer.
    fcmToken: v.optional(v.string()),
    // Per-field visibility — each value is "public" | "friends" | "nobody".
    // username + name are always public since they're identity. Missing keys
    // read as `visibility.ts`'s DEFAULT_LEVEL on both server and client; this object stores exactly what the user has set, verbatim.
    visibility: v.optional(
      v.object({
        avatar: v.optional(v.string()),
        status: v.optional(v.string()),
        lastSeen: v.optional(v.string()),
        // Whether this user's read receipts ("SEEN" indicator) are surfaced
        // to message senders. Reader-side control: when "nobody", the server
        // omits this user's lastReadAt from getReadState responses.
        seen: v.optional(v.string()),
        friendRequests: v.optional(v.string()), // "public" | "nobody"
        // ── Feed board ───────────────────────────────────────────────────
        // All three are "friends" | "nobody" — never "public". The board is
        // friends-only by construction and a "public" value here would be a
        // lie the UI could not honour, so `updateVisibility` refuses it.
        //
        // Absent reads as "friends" for `feed`/`puzzle` and as "nobody" for
        // `pointsPast`, which is the split the product asks for: today is
        // shared, history is opt-in. That is the ONE place in this object
        // where a missing key does not mean "nobody", so it is spelled out at
        // the single read site (feed.ts `visibilityOf`) rather than being
        // re-derived per caller.
        feed: v.optional(v.string()),        // my HIGHLIGHTS (photos) reach friends
        points: v.optional(v.string()),      // my POINTS (jinx/fate/…) reach friends
        puzzle: v.optional(v.string()),      // my daily puzzle score is comparable
        pointsPast: v.optional(v.string()),  // friends may look past today
        // "Share my reads in vanishing chats". Only meaningful when `seen`
        // is "nobody"; absent/false = off. Boolean (not a level) because it
        // is a private consent switch, never shown to anyone else.
        vanishShareReads: v.optional(v.boolean()),
      })
    ),
    // Supervised (child) accounts. Absent === "adult" — every pre-existing
    // row, so there is nothing to backfill. A child account is created by a
    // guardian via `family.createChildAccount`, can only sign in by redeeming
    // a pairing code (never a password), and cannot sign itself out.
    accountType: v.optional(v.string()), // "adult" | "child"
    // Birth year: set by the guardian for a child account, and by the person
    // themselves (with `birthMonth`) at sign-up or on the age sheet. Self or
    // staff only, never shown to anyone else. Rules: `ageCore.ts`.
    birthYear: v.optional(v.number()),
    birthMonth: v.optional(v.number()), // 1 to 12
    // When the person gave their own age. Absent = they still owe the age
    // sheet (accounts from before 2026-11-17, and old builds' sign-ups). Once
    // set the age is locked: only staff can change it (`moderation.staffResetAge`
    // / `staffLowerAge`).
    ageGivenAt: v.optional(v.number()),
    // Restricted for age: the account gave an age under 13. Set by
    // `moderation.restrictForAge`, which revokes every session with reason
    // "age"; `mintSession` and `resolveSession` then answer AGE_RESTRICTED.
    ageRestrictedAt: v.optional(v.number()),
    // The one staff reset this account is allowed (`moderation.staffResetAge`):
    // when, which staff member, and why. Set once, never cleared, so a second
    // reset is refused.
    ageResetAt: v.optional(v.number()),
    ageResetBy: v.optional(v.string()),
    ageResetReason: v.optional(v.string()),
    // What this child is allowed to do without asking. Guardian-controlled
    // via `family.setChildPolicy`; the child can never edit it. Only ever set
    // on accountType === "child" rows.
    childPolicy: v.optional(
      v.object({
        publicRoomsEnabled: v.boolean(), // false → Discover is hidden entirely
        callsEnabled: v.boolean(),
        mediaEnabled: v.boolean(),       // photo/video/voice sends
        canRequestContacts: v.boolean(), // "ask to add someone"
        canCreateRooms: v.boolean(),
        // Static and live location shares. OPTIONAL where its five siblings
        // are required, and that is not laziness: every child account written
        // before this flag existed has a stored policy object without it, and
        // a required field here would make those rows fail schema validation
        // on the next `setChildPolicy` write — i.e. would break the one
        // mutation a guardian would use to set it.
        //
        // The absent case is read as `false` at the enforcement site
        // (`guardOutgoing`), so an un-backfilled child cannot share location
        // until a guardian says so. See LOCATION_POLICY_FLAG in childGuard.ts.
        locationSharingEnabled: v.optional(v.boolean()),
      })
    ),
    // Moderation: an account a moderator has banned. Set by
    // `moderation.banUser`, cleared by `moderation.unbanUser`. While set,
    // `sessionCore.requireSession` and `mintSession` refuse the account with
    // ACCOUNT_SUSPENDED, search hides it, and its public-room memberships are
    // gone. Absent on every account in good standing.
    suspendedAt: v.optional(v.number()),
    suspendedBy: v.optional(v.id("users")),
    // The EULA the account agreed to, and when. Absent on accounts created
    // before acceptance was asked for, and on accounts an old client created
    // without the checkbox; both are stopped by the in-app acceptance sheet
    // until `terms.accept` runs. See `terms.ts` for the version number.
    termsAcceptedAt: v.optional(v.number()),
    termsVersion: v.optional(v.number()),
    // Lowercased "<username> <name>", the one field `search_users` indexes.
    // Derived: every write of `name` or `username` goes through
    // `userSearch.searchNameOf`; `userSearch.backfillSearchName` fills the rest.
    searchName: v.optional(v.string()),
  })
    .index("by_username", ["username"])
    .searchIndex("search_users", { searchField: "searchName" }),

  // Per-device push registration. One row per (userId, deviceId) — every
  // logged-in device gets its own entry so a sibling device login doesn't
  // overwrite this device's wake-up token. Replaces the single-string
  // voipToken/fcmToken fields on `users` (those remain as a read-only
  // fallback for clients that haven't relogged since the migration).
  // `voipPush.sendVoip` fans out across all rows for a user; on dead-token
  // errors we clear just the affected row, not the user's other devices.
  userDevices: defineTable({
    userId: v.id("users"),
    deviceId: v.string(),                    // client-persisted UUIDv4
    platform: v.string(),                    // "ios" | "ios-simulator" | "android" | "macos" | "windows" | "linux" | "web"
    voipToken: v.optional(v.string()),       // iOS PushKit — topic <bundle>.voip
    // Regular APNs alert/background token, from
    // application(_:didRegisterForRemoteNotificationsWithDeviceToken:).
    // NOT interchangeable with voipToken: different token, different topic
    // (`<bundle>`). Sending one on the other's topic gets a 400
    // DeviceTokenNotForTopic — and since the dead-token sweep would then
    // clear a perfectly good token, crossing them silently stops a phone
    // ringing. `push.ts` never reads voipToken for exactly this reason.
    apnsToken: v.optional(v.string()),
    // APNs environment both iOS tokens were minted under. Debug/dev builds
    // produce sandbox tokens, distribution (TestFlight/App Store) builds
    // produce production tokens; the two are NOT interchangeable. Stored
    // per-device so one deployment can reach both. Missing → fall back to
    // the APNS_SANDBOX env default. Resolved from the embedded provisioning
    // profile, not the build mode — see AppDelegate.apnsEnvironment().
    apnsEnv: v.optional(
      v.union(v.literal("sandbox"), v.literal("production")),
    ),
    // Bundle id of the build that minted both iOS/macOS tokens; the APNs
    // topic is `<apnsBundle>` / `<apnsBundle>.voip`. Same idea as apnsEnv: the
    // app moved bundles on 2026-11-24 (chatTest-20241220 → MonkeyChatUIKit),
    // and old and new installs live side by side. Missing → the first entry
    // of APNS_BUNDLE_ID, i.e. a build from before the field existed. Only ids
    // in `pushTransport.APNS_BUNDLES` are stored.
    apnsBundle: v.optional(v.string()),
    // Sealed push (docs/design/e2ee.html 10.1b): this device's 32-byte push
    // key, base64url. Every APNs/PushKit/FCM payload for the device is
    // AES-GCM sealed under it, so Apple and Google see no content. A SECRET:
    // never log it, never return it from a query. Absent = legacy plaintext.
    pushKey: v.optional(v.string()),
    fcmToken: v.optional(v.string()),        // Android FCM
    // Web Push subscription (RFC 8030), on `platform: "web"` rows only. The
    // three fields are what `PushSubscription.toJSON()` yields, and all three
    // are needed: the endpoint says which push service to POST to, and the
    // two keys seed the RFC 8291 payload encryption. Cleared together.
    webEndpoint: v.optional(v.string()),
    webP256dh: v.optional(v.string()),       // base64url, 65-byte P-256 pubkey
    webAuth: v.optional(v.string()),         // base64url, 16-byte auth secret
    // Per-device notification opt-out. `undefined` means enabled, so every
    // row that predates this field keeps working untouched.
    //
    // Governs ALERT pushes only. A ringing call is not a notification
    // preference — silencing chat should never silence the phone — so
    // voipPush deliberately ignores it.
    pushEnabled: v.optional(v.boolean()),
    // Per-device opt-out for the once-a-day "you haven't played today" nudge,
    // and ONLY that. Separate from `pushEnabled` above on purpose: the whole
    // point of a daily broadcast having a switch is that turning it off must
    // not also cost you your messages. `undefined` means enabled, so every row
    // predating the field keeps working. See dailyNudge.ts.
    gameRemindersEnabled: v.optional(v.boolean()),
    // Per-device opt-out for FRIEND ACTIVITY — "Ada posted a highlight",
    // "Ada finished Queens in 2:14". Its own switch for the same reason
    // `gameRemindersEnabled` has one: this is the only class of push in the
    // app whose volume is set by other people, so the person who has twelve
    // chatty friends must be able to quiet it without also quieting the
    // twelve people talking to them. `undefined` means enabled, so every row
    // predating the field keeps working. See socialPush.ts.
    friendActivityEnabled: v.optional(v.boolean()),
    // Human-readable label shown in the "Move call here" pill. Captured
    // from `UIDevice.current.name` / `Host.current().localizedName` /
    // `Settings.Global.DEVICE_NAME` etc. at login. Optional — clients
    // fall back to a friendly platform name when missing.
    deviceName: v.optional(v.string()),
    // Whispers: this build can draw a whisper and answer inside it. Set once by
    // `whispers:markDeviceReady`; a person is whisper-ready when every counted
    // device is (see `whisperCore.readinessOf`).
    whisperReady: v.optional(v.boolean()),
    // The language this device's app SETTLED on — not the device language and
    // not the user's override, but the one Flutter resolved from both against
    // `AppLocalizations.supportedLocales`. A BCP-47-ish tag: "tr", "pt-BR".
    //
    // Per device rather than per user because it is a property of the running
    // app, not of the person: a shared family handset in Turkish and its
    // owner's laptop in English are both correct at once, and the notification
    // each receives should read in the language its own screen is already in.
    // Written by `setDeviceContext`, which the client re-runs whenever the
    // resolved locale changes.
    locale: v.optional(v.string()),
    // Minutes this device's wall clock is ahead of UTC — `+180` in Istanbul,
    // `-480` in California. Every real zone is a multiple of 15 (Kathmandu is
    // +345, Chatham +765), which is why the nudge cron ticks quarter-hourly.
    //
    // A raw offset rather than an IANA zone name because that is what Dart can
    // report without a plugin, and it is re-uploaded on every resume — so
    // travel and DST are both picked up the next time the app is opened, and
    // a device that has not been opened in weeks has a stale `lastSeenAt` that
    // already excludes it from the audience.
    tzOffsetMinutes: v.optional(v.number()),
    lastSeenAt: v.number(),
    createdAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_user_device", ["userId", "deviceId"])
    // Account-change eviction: one physical device, one account. `upsertDevice`
    // deletes every OTHER user's row for the deviceId it is registering, so a
    // phone that signs in as B after A stops carrying A's push credentials.
    .index("by_device", ["deviceId"])
    // Token-reassignment dedupe. A push token is unique to one device-app
    // pair at any moment, so a token appearing under a second (userId,
    // deviceId) means it moved and the old row must stop being pushed to.
    // Indexed rather than `.filter()`-scanned — the original voipToken sweep
    // reads the whole table on every login.
    .index("by_voip_token", ["voipToken"])
    .index("by_apns_token", ["apnsToken"])
    .index("by_fcm_token", ["fcmToken"])
    .index("by_web_endpoint", ["webEndpoint"])
    // Bounds `push.coverageReport` to devices that have been seen recently,
    // so "can we actually reach our users" stays a cheap question to ask.
    .index("by_last_seen", ["lastSeenAt"])
    // "Whose clock reads noon right now?" — the whole audience query for the
    // daily nudge, in one equality probe plus a range on the second column.
    // Without the `lastSeenAt` suffix this would hand back every device that
    // ever registered in that zone and filter them in code, which is the shape
    // that turns one cron tick into a full-table scan.
    .index("by_tz_offset", ["tzOffsetMinutes", "lastSeenAt"]),

  friendships: defineTable({
    userId: v.id("users"),
    friendId: v.id("users"),
    status: v.string(), // "pending" | "accepted"
    createdAt: v.number(),
    respondedAt: v.optional(v.number()),
    roomType: v.optional(v.string()),
    messageLifetime: v.optional(v.number()),
    // "seen" | "sent": when a secret DM's message life counts from.
    messageClock: v.optional(v.union(v.literal("seen"), v.literal("sent"))),
    initialMessage: v.optional(v.string()),
    roomId: v.optional(v.id("rooms")),
    // ── Supervision relay ────────────────────────────────────────────────
    // How far a pending request has been released along the guardian chain:
    //
    //   child A → child B    A's guardian → B's guardian → B decides
    //   child A → adult B    A's guardian →                B decides
    //   adult A → child B                   B's guardian → B decides
    //   adult A → adult B                                  B decides
    //
    // A party who has not been released to sees NOTHING — the row is filtered
    // out of their incoming list and no push fires. `undefined` means "fully
    // visible to the recipient" so every pre-existing row keeps working with
    // no migration.
    stage: v.optional(v.string()),
    //   "awaitingSenderGuardian" | "awaitingRecipientGuardian" | "awaitingRecipient"
    deniedBy: v.optional(v.string()),
    //   "senderGuardian" | "recipientGuardian" | "recipient"
    // When the recipient set a pending request aside ("Ignore"). Recipient-only
    // state: the sender's outgoing list never returns it, so to them the
    // request just waits. Out of the badge, still acceptable at any time, and
    // the pending row keeps blocking re-sends.
    ignoredAt: v.optional(v.number()),
  })
    .index("by_user", ["userId"])
    .index("by_friend", ["friendId"])
    .index("by_pair", ["userId", "friendId"])
    // Guardian queue lookups: "requests my child sent that I must release"
    // and "requests addressed to my child that I must release".
    .index("by_stage_user", ["stage", "userId"])
    .index("by_stage_friend", ["stage", "friendId"])
    // Room teardown: a DM's friendship stops naming the deleted room (SET NULL).
    .index("by_room", ["roomId"]),

  rooms: defineTable({
    name: v.string(),
    description: v.optional(v.string()),
    createdBy: v.id("users"),
    createdAt: v.number(),
    isPrivate: v.boolean(),
    memberCount: v.number(),
    passwordHash: v.optional(v.string()),
    // New fields
    type: v.optional(v.string()),          // "regular" | "secret"
    messageLifetime: v.optional(v.number()), // auto-expiry in seconds
    // ── Vanish mode (see vanish.ts) ──────────────────────────────────────
    // Regular rooms only; toggled by `vanish.setVanishMode`. Messages sent
    // while this is true get `vanishUntil`.
    vanishMode: v.optional(v.boolean()),
    // Seconds a vanishing message lives after everyone it was sent to has
    // seen it: 10 (default), 60 or 3600.
    vanishAfterSeen: v.optional(v.number()),
    // Secret rooms only: when `messageLifetime` starts counting. Absent
    // means "sent" (the original behaviour, untouched: `expiresAt` + one
    // job per message). "seen" means the lifetime counts from everyone having
    // seen the message, on the vanish machinery (`vanishUntil`, no `expiresAt`).
    messageClock: v.optional(v.union(v.literal("seen"), v.literal("sent"))),
    avatarStorageId: v.optional(v.id("_storage")),
    lastMessage: v.optional(v.string()),
    lastMessageTime: v.optional(v.number()),
    // When this room's current burst of messages last made a sound — the
    // server's half of the burst rule, for the Mac and web banners that
    // cannot keep one on the device. See alertBurst.ts. Absent until the
    // room's first push after the field shipped.
    alertBurstAt: v.optional(v.number()),
    // Who sent the message `lastMessage` previews. Written wherever the
    // preview is, in the same patch, so it costs no extra invalidation. The
    // client reads it (`ChatRoom.lastMessageSenderId`) to tell its OWN newest
    // message from an inbound one: without it a room whose last message you
    // sent from another device looked unread and made the desktop ping.
    // Absent on rooms whose last write predates the field.
    lastMessageSenderId: v.optional(v.id("users")),
    // Set only on rooms the APP owns rather than people — see
    // `systemAccount.SYSTEM_ROOM_LOGS`. Absent on every ordinary room, and the
    // client reads it straight off the row (`listUserRooms` spreads the whole
    // document) to decide which chrome the room gets.
    system: v.optional(v.string()),
    // What MEMBERS may post here: the name of a preset in
    // `roomPolicy.POSTING_PRESETS` ("open" | "readOnly" | "agent"). Absent on
    // every ordinary room, which resolves to "open" (today's behaviour), and on
    // a system room resolves to "readOnly" until stamped. System accounts and
    // internal writers are never bound by it. See `roomPolicy.ts`.
    postingPolicy: v.optional(postingPresetValidator),
    // ── Who may widen the room ──────────────────────────────────────────
    //
    // Both absent on every room written before they existed, and both read
    // through a default that preserves exactly the behaviour those rooms
    // already had. No backfill.
    //
    //   membersCanInvite — may a plain member invite one of their friends?
    //     Defaults to TRUE (`roomAdmin.membersMayInvite`). An admin turning it
    //     off narrows invites to admins; it never gates the LINK, which is
    //     admin-only regardless — a member handing out a permanent join token
    //     is a different and much larger act than naming one person.
    //   linkJoinPolicy — what redeeming the invite link does. "open" (the
    //     default) puts the holder straight in: the link IS the secret, and
    //     rotating it is how an admin takes that back. "approval" turns a
    //     redemption into a `roomJoinRequests` row an admin rules on, for
    //     rooms where holding the link should not be the whole test.
    membersCanInvite: v.optional(v.boolean()),
    linkJoinPolicy: v.optional(v.string()), // "open" | "approval"
    // Tombstone: set by `deletionCore.startRoomDeletion`, which also renames
    // the room and makes it private. Checked on rows already in hand; no index.
    deletingAt: v.optional(v.number()),
    // Highest `messages.seq` handed out in this room (C1, docs/backend/c1-cursors-design.md).
    // Undefined = a room the seq backfill has not reached: unread falls back
    // to the legacy `createdAt` scan. New rooms are born with 0 (`dbHooks.ts`).
    lastSeq: v.optional(v.number()),
    // Newest `@everyone` message: its seq and sender, stamped in the same
    // patch that assigns the seq (`roomStateCore.prepareMessageInsert`).
    lastEveryoneSeq: v.optional(v.number()),
    lastEveryoneBy: v.optional(v.id("users")),
    // End-to-end encryption state (docs/design/e2ee.html 18, decision 2026-12-06).
    // 1 once every live device of every member holds keys and the room's MLS
    // group exists (`e2eeRooms.upgradeRoom` flips it atomically). Never goes
    // back to plaintext. From then on `messages.send` refuses plaintext and
    // the room takes only `messages.e2ee` rows plus the closed server-row
    // allowlist. Absent on every room written before it existed; an old build
    // ignores it and sees "update to read" placeholders instead of ct rows.
    e2ee: v.optional(v.literal(1)),
    // When the room turned encrypted, for the transcript's "encryption on" line.
    e2eeAt: v.optional(v.number()),
    // Whispers (docs/design/whispers.html D8): messages only some members see.
    // Unset = on for private groups, off for public (Discover) rooms. Always
    // read through `whisperCore.whispersAllowedFor`.
    whispers: v.optional(v.union(v.literal("on"), v.literal("off"))),
  })
    .index("by_name", ["name"])
    .index("by_last_activity", ["lastMessageTime"])
    // Discover lists public rooms only.
    .index("by_visibility", ["isPrivate"])
    .index("by_visibility_activity", ["isPrivate", "lastMessageTime"])
    // "Does any room still show this file?" The release-side guard for room
    // photos (`files.fileInUse`) and the proposal-side refusal.
    .index("by_avatar", ["avatarStorageId"])
    // Account deletion: rooms whose `createdBy` names the departing user, to
    // re-point at the current owner seat.
    .index("by_created_by", ["createdBy"]),

  // Who may read a room: one row per membership, written only on join and
  // leave so live queries can check it without re-running on every receipt.
  // See `roomAccess.ts`.
  roomAccess: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
  })
    .index("by_room_user", ["roomId", "userId"])
    .index("by_user", ["userId"]),

  // How many rooms each user is in, so `addMembership` checks the per-user cap
  // with one point read instead of reading up to 500 `roomMembers` rows. Its own
  // table (not a field on `users`) so a join never re-runs a subscription that
  // reads the user. A MISSING row means "not counted yet", never zero. See
  // `roomCounts.ts`.
  userRoomCounts: defineTable({
    userId: v.id("users"),
    count: v.number(),
  }).index("by_user", ["userId"]),

  // Exact totals for a room's shared-content tabs, so room info reads one row
  // instead of scanning every tab's index on every open. Kept current by the
  // `messages` write hook in `dbHooks.ts`, which every mutation goes through,
  // so no write path can forget it. A MISSING row means "not counted yet" for
  // a room older than the backfill, and zero for one created after it. See
  // `contentCounts.ts`.
  roomContentCounts: defineTable({
    roomId: v.id("rooms"),
    photos: v.number(),
    // Videos and video notes: the MEDIA tab shows both.
    videos: v.number(),
    files: v.number(),
    voice: v.number(),
    links: v.number(),
    // Set by the backfill for a room with too much to count in one
    // transaction: the hook leaves it alone and reads fall back to the
    // bounded "99+" answer.
    tooLarge: v.optional(v.boolean()),
  }).index("by_room", ["roomId"]),

  // Derived, one row per user: exactly what push targeting needs, so
  // `push._loadAlertTargets` reads one doc instead of every device and every
  // session. The alertable devices (pushEnabled, a credential, AND a live
  // session on that handset), kept current by the `userDevices` and `sessions`
  // write hooks in `dbHooks.ts`. A MISSING row means "not computed yet": readers
  // fall back to the old computation. See `userDerivedCore.ts`.
  userPushState: defineTable({
    userId: v.id("users"),
    devices: v.array(
      v.object({
        // A `userDevices` id, kept as a string so this derived copy is not a
        // reference the deletion rules must chase.
        deviceRowId: v.string(),
        deviceId: v.string(),
        platform: v.string(),
        apnsToken: v.optional(v.string()),
        apnsEnv: v.optional(
          v.union(v.literal("sandbox"), v.literal("production")),
        ),
        apnsBundle: v.optional(v.string()),
        pushKey: v.optional(v.string()),
        fcmToken: v.optional(v.string()),
        web: v.optional(
          v.object({
            endpoint: v.string(),
            p256dh: v.string(),
            auth: v.string(),
          }),
        ),
        locale: v.optional(v.string()),
      }),
    ),
  }).index("by_user", ["userId"]),

  // Derived, one row per user: pending requests and invitations addressed to
  // them that have been released to them (the badge's non-message part). Kept
  // current by the `friendships` and `roomInvitations` write hooks. A MISSING
  // row means "not computed yet": `badges.badgeTotalFor` falls back to scanning.
  userBadgeCounts: defineTable({
    userId: v.id("users"),
    requests: v.number(),
    invites: v.number(),
  }).index("by_user", ["userId"]),

  roomMembers: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    joinedAt: v.number(),
    // "owner" | "admin" | "member".
    //
    // THIS ROW IS THE AUTHORITY on what someone may do in a room. It did not
    // used to be: every check in `rooms.ts` tested `rooms.createdBy` instead,
    // which made the role decorative and capped a group at exactly one
    // privileged person — the one who happened to create it. `roomAdmin.ts`
    // now reads this field and nothing else, and `rooms.createdBy` is left as
    // what it always honestly was, a record of who opened the room.
    //
    // Exactly one "owner" per room, kept true by `roomAdmin.transferOwnership`
    // (which demotes the old owner in the same mutation) and by the heir
    // promotion in `auth.purgeUser`. Rooms written before the admin tier
    // existed have one "owner" and the rest "member", which is already valid.
    role: v.string(),
  })
    // No standalone `by_room` — `by_room_user` alone serves every "all
    // members of this room" read as a prefix scan on `roomId`.
    .index("by_user", ["userId"])
    .index("by_room_user", ["roomId", "userId"])
    // Owner re-seating when the owner leaves or is deleted: the longest-standing
    // admin or member, without reading the whole room.
    .index("by_room_role", ["roomId", "role"]),

  // C1: the member's PRIVATE per-room state (was on `roomMembers`). Read by the
  // chat list, badges, push mute checks and send; NOT written by delivery
  // reports, so a delivery re-runs nothing here. unread =
  // room.lastSeq - readSeq - gaps(readSeq, lastSeq] - own messages not gapped.
  // Every membership has exactly one (the backfill in `roomStateMigration.ts`
  // is finished; `roomAdmin.addMembership` creates it with the roster row).
  roomUserState: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    readSeq: v.number(),
    // Today's `lastReadAt`: the unread anchor and push's "already read" check.
    readAt: v.optional(v.number()),
    // Own messages above `readSeq` (consecutive sends coalesce), at most 8.
    ownRuns: v.optional(v.array(v.object({ from: v.number(), to: v.number() }))),
    // A 9th run was needed: runs are dropped and unread uses the capped scan
    // until `markRoomRead` moves `readSeq` past everything.
    ownOverflow: v.optional(v.boolean()),
    archived: v.boolean(),
    archivedAt: v.optional(v.number()),
    isPinned: v.optional(v.boolean()),
    pinnedAt: v.optional(v.number()),
    muteNotifications: v.optional(v.boolean()),
    muteBadges: v.optional(v.boolean()),
    mutedUntil: v.optional(v.number()),
    // A DM's other member, so the chat list needs no member scan.
    dmPeerId: v.optional(v.id("users")),
    vanishShareReads: v.optional(v.boolean()),
    // Whispers: this member's own unread whispers and the newest one they can
    // see (the per-viewer half of the room's unread and preview; the room doc
    // never holds a whisper). `text` is the same short preview as `rooms.lastMessage`.
    whisperUnread: v.optional(v.number()),
    whisperLast: v.optional(
      v.object({
        messageId: v.id("messages"),
        text: v.string(),
        at: v.number(),
        senderId: v.id("users"),
      }),
    ),
  })
    .index("by_user_archived", ["userId", "archived"])
    .index("by_room_user", ["roomId", "userId"]),

  // C1: the member's PUBLIC cursors (was on `roomMembers`): what other members
  // see as ticks. Written by delivery and read reports; read by read-state /
  // seen-by and vanish only, never by the chat list.
  roomReceipts: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    lastReadAt: v.optional(v.number()),
    lastDeliveredAt: v.optional(v.number()),
    readClock: v.optional(v.number()),
    deliveredClock: v.optional(v.number()),
    // Vanish "seen" cursor; initialised to `joinedAt` so it never reads absent.
    vanishSeenAt: v.number(),
    seenVisibility: v.optional(v.string()),
  })
    .index("by_room_user", ["roomId", "userId"])
    .index("by_user", ["userId"]),

  // C1: one row per deleted message that had a `seq` (and was younger than
  // `GAP_HORIZON`), so unread can subtract the holes. Cascades with the room.
  messageGaps: defineTable({
    roomId: v.id("rooms"),
    seq: v.number(),
    // The deleted message's `createdAt`.
    at: v.number(),
  })
    .index("by_room_seq", ["roomId", "seq"])
    // Retention: gaps past the horizon are never counted (retention.gcMessageGaps).
    .index("by_at", ["at"]),

  // One row per receipt cursor move (replaces rewriting `receiptLogs.entries`,
  // ~4 KB per move, with a ~100 B insert). `at` is the cursor position the move
  // reached (a message `createdAt`; indexed, so "first move that covered this
  // message" is one range read), `clock` the wall-clock time of the move (0 =
  // unknown stretch), `seq` a per-(room,user,kind) counter that lets the writer
  // trim to the newest 200 moves without counting. See receipts.ts.
  receiptMoves: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    kind: v.union(v.literal("read"), v.literal("delivered")),
    at: v.number(),
    clock: v.number(),
    seq: v.number(),
  })
    .index("by_room_user_kind_at", ["roomId", "userId", "kind", "at"])
    .index("by_user", ["userId"]),

  // Debounce for the "you read this room" dismissal push to the reader's other
  // devices. At most one live row per (room, user) while reads keep coming. See
  // readDismiss.ts.
  dismissPending: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    until: v.number(),
    trailing: v.boolean(),
  })
    .index("by_room_user", ["roomId", "userId"])
    .index("by_user", ["userId"]),

  // Both send-rate windows (10 s and 1 h) for one user in a single row, so a
  // send is one write instead of two. See messages.ts `throttleSend`.
  sendBuckets: defineTable({
    userId: v.id("users"),
    shortStart: v.number(),
    shortCount: v.number(),
    hourStart: v.number(),
    hourCount: v.number(),
  }).index("by_user", ["userId"]),

  // ── Group invites ─────────────────────────────────────────────────────────

  // The room's join token. ONE row is live per room at a time — see
  // `roomInvites.rotate`, which stamps `revokedAt` on the outgoing row in the
  // same mutation that inserts the replacement. Old rows are kept, not
  // deleted, so a redemption attempt on a rotated code can answer
  // INVITE_REVOKED instead of the indistinguishable INVITE_NOT_FOUND, and so
  // an admin can see that a link was rotated rather than never made.
  //
  // The `code` is the whole secret and the whole address: the shared URL is
  // just `<site>/j/<code>`, and typing the code by hand is the same act as
  // opening the link. There is no second "invite code" concept — one token,
  // rendered two ways.
  roomInvites: defineTable({
    roomId: v.id("rooms"),
    // Uppercase, from `roomInvites.ALPHABET` — no O/0/I/1, because this is
    // read aloud and retyped. Stored exactly as generated; redemption
    // normalizes the caller's input rather than the stored value.
    code: v.string(),
    createdBy: v.id("users"),
    createdAt: v.number(),
    // Set the moment a newer link replaces this one, or an admin revokes
    // without issuing a replacement. A row with this set is dead forever.
    revokedAt: v.optional(v.number()),
    // Optional admin-set limits. Absent means "no limit" for both, which is
    // the default an admin gets without opening the sheet.
    //
    // Both are checked at redemption against the SERVER's clock and the
    // stored counter, never trusted from the client, and neither is swept:
    // an expired or exhausted row simply stops redeeming. There is nothing
    // to garbage-collect and nothing that can fire late.
    expiresAt: v.optional(v.number()),
    maxUses: v.optional(v.number()),
    // Incremented on every redemption that actually admits someone — a join
    // request that an admin later rejects still counted, because the link
    // did its work. Existing members re-opening the link do not count.
    useCount: v.number(),
  })
    .index("by_code", ["code"])
    .index("by_room", ["roomId"])
    // The room's live link: `revokedAt` unset sorts lowest, so
    // `eq("revokedAt", undefined)` reads exactly the un-revoked rows.
    .index("by_room_revoked", ["roomId", "revokedAt"])
    // Account teardown: links this user issued.
    .index("by_creator", ["createdBy"])
    // Retention sweeps (retention.ts): links revoked or expired 90+ days ago.
    // Both fields are optional, so the sweeps bound both ends.
    .index("by_revoked", ["revokedAt"])
    .index("by_expires", ["expiresAt"]),

  // A directed invite: one member naming one person, who then accepts or
  // rejects. Deliberately the same shape as a friend request in `friendships`
  // — including the guardian relay in `stage` — because it is the same social
  // act and must not behave differently when either party is a child.
  //
  // Separate from `roomJoinRequests` even though both end in a membership,
  // because they point opposite ways: this one is the ROOM asking a person,
  // and needs the invitee's yes; that one is a person asking the room, and
  // needs an admin's. Merging them would mean one table where "who decides"
  // depends on a direction column, and every query would have to remember it.
  roomInvitations: defineTable({
    roomId: v.id("rooms"),
    inviterId: v.id("users"),
    inviteeId: v.id("users"),
    status: v.string(), // "pending" | "accepted" | "rejected" | "cancelled"
    createdAt: v.number(),
    respondedAt: v.optional(v.number()),
    // Same three values and same meaning as `friendships.stage`, resolved by
    // the same `childGuard.initialStageFor`. Absent means fully visible to
    // the invitee. A party who has not been released to sees NOTHING — the
    // row is filtered out of their list and no push fires.
    stage: v.optional(v.string()),
  })
    // The invitee's pending list, which is the query that runs constantly.
    .index("by_invitee_status", ["inviteeId", "status"])
    // "Is this person already invited here?" — the duplicate guard, and the
    // per-room roster of outstanding invites. Prefix-scannable on roomId
    // alone, so it serves both without a separate by_room index.
    .index("by_room_invitee", ["roomId", "inviteeId"])
    .index("by_inviter", ["inviterId"])
    // Guardian queues, mirroring `friendships`.
    .index("by_stage_invitee", ["stage", "inviteeId"])
    .index("by_stage_inviter", ["stage", "inviterId"])
    // Retention sweep (retention.ts): decided rows only, never "pending".
    .index("by_status_responded", ["status", "respondedAt"]),

  // Someone redeemed the link on a room whose `linkJoinPolicy` is "approval".
  // They are not a member yet and cannot read anything; this row is only the
  // question, and any admin may answer it.
  roomJoinRequests: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    // Which link let them ask. Kept so rotating a link can also be read as
    // "these pending requests came in on the code I just killed", and so a
    // request survives its invite row being rotated away.
    inviteId: v.optional(v.id("roomInvites")),
    status: v.string(), // "pending" | "approved" | "rejected"
    createdAt: v.number(),
    decidedAt: v.optional(v.number()),
    decidedBy: v.optional(v.id("users")),
  })
    // The admin queue for one room.
    .index("by_room_status", ["roomId", "status"])
    // Duplicate guard, and "have I already asked?" for the requester's UI.
    .index("by_room_user", ["roomId", "userId"])
    .index("by_user", ["userId"])
    // Account teardown: requests this user ruled on.
    .index("by_decider", ["decidedBy"])
    // A deleted link clears the pointer on the requests that came in on it.
    .index("by_invite", ["inviteId"])
    // Retention sweep (retention.ts): decided rows only, never "pending".
    .index("by_status_decided", ["status", "decidedAt"]),

  // A member who may NOT edit the room asking for it to be edited anyway —
  // "use this photo instead", "call it Trip 2026". See `roomChangeRequests.ts`
  // for why the admin-only rule on `rooms.updateRoom` grew an answer rather
  // than being loosened.
  //
  // Separate from `roomJoinRequests` even though both are a person asking an
  // admin for something: that one is answered by a membership and comes from
  // somebody who cannot see the room, this one is answered by a patch to the
  // room document and comes from somebody already inside it. One table would
  // mean half the columns null depending on a discriminator.
  //
  // At most ONE pending row per (room, user, field) — `propose` replaces
  // rather than queueing, which is both the flood control and what somebody
  // who picks a second photo actually meant.
  roomChangeRequests: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    // "avatar" | "name" | "description". A field this build has never heard of
    // is refused at `propose`; nothing reads this without matching it.
    field: v.string(),
    // The proposed text, for "name" and "description". An empty string is a
    // real proposal on a description — "take it off" — and is why this is not
    // collapsed into "absent means unset".
    value: v.optional(v.string()),
    // The proposed picture, for "avatar". Already uploaded: the file exists
    // from the moment the row does, and every ending except approval releases
    // it (see `releaseProposal`), because the row is then its last pointer.
    storageId: v.optional(v.id("_storage")),
    // "pending" | "approved" | "rejected". A WITHDRAWN row is deleted rather
    // than stamped — "forget I asked" that leaves something for an admin to
    // read later is not a withdrawal.
    status: v.string(),
    createdAt: v.number(),
    decidedAt: v.optional(v.number()),
    decidedBy: v.optional(v.id("users")),
  })
    // The admin queue for one room.
    .index("by_room_status", ["roomId", "status"])
    // The replace-my-own-suggestion guard, the proposer's own view, and —
    // prefix-scanned on roomId alone — the room teardown sweep.
    .index("by_room_user", ["roomId", "userId"])
    // Account teardown, both directions.
    .index("by_user", ["userId"])
    .index("by_decider", ["decidedBy"])
    // "Does another request hold this file?" See `files.fileInUse`.
    .index("by_storage", ["storageId"])
    // Retention sweep (retention.ts): decided rows only, never "pending".
    .index("by_status_decided", ["status", "decidedAt"]),

  // ── Family ────────────────────────────────────────────────────────────────

  // Who supervises whom. A child may have several guardians; ANY of them can
  // approve, deny, or revoke — approvals are not quorum-based.
  guardianships: defineTable({
    guardianId: v.id("users"),
    childId: v.id("users"),
    role: v.string(), // "primary" | "guardian"
    createdAt: v.number(),
  })
    .index("by_guardian", ["guardianId"])
    .index("by_child", ["childId"])
    .index("by_pair", ["guardianId", "childId"]),

  // Short-lived, single-use codes that hand a child account to a device.
  // The plaintext six digits never touch the database — the client hashes
  // them with the same sha256 helper it uses for passwords, and we compare
  // hashes. A code is dead the moment it is redeemed or `expiresAt` passes.
  pairingCodes: defineTable({
    childId: v.id("users"),
    createdByGuardianId: v.id("users"),
    codeHash: v.string(),
    expiresAt: v.number(),
    consumedAt: v.optional(v.number()),
    consumedDeviceId: v.optional(v.string()),
  })
    .index("by_child", ["childId"])
    .index("by_codeHash", ["codeHash"])
    // Account teardown: codes a departing guardian minted for other children.
    .index("by_creator", ["createdByGuardianId"])
    // Retention sweep (retention.ts): a consumed code is past its expiry too.
    .index("by_expires", ["expiresAt"]),

  // "Continue as @name" on a new device of the same Apple / Google account
  // (`continueKeys.ts`). The plaintext key lives only in that account's synced
  // credential store (iCloud Keychain, Google Password Manager); we keep its
  // sha256. Bounded by its parent: at most CONTINUE_KEYS_PER_USER rows per
  // user, oldest evicted on mint, and cascaded with the account.
  continueKeys: defineTable({
    userId: v.id("users"),
    keyHash: v.string(),
    createdAt: v.number(),
    lastUsedAt: v.optional(v.number()),
  })
    .index("by_keyHash", ["keyHash"])
    // Mint-time cap and account teardown.
    .index("by_user", ["userId"]),

  // Short-lived, single-use codes that hand a child's device BACK — the exact
  // inverse of `pairingCodes`, and deliberately a separate table rather than a
  // `purpose` field on that one.
  //
  // `redeemPairingCode` finds codes by `codeHash` alone. Were both kinds to
  // share a table, a single missed purpose-check would let a release code be
  // redeemed as a *sign-in* code — a child who watched a parent release one
  // handset could pair themselves onto another. Separate tables make that
  // impossible structurally instead of by remembering to check.
  releaseCodes: defineTable({
    childId: v.id("users"),
    createdByGuardianId: v.id("users"),
    codeHash: v.string(),
    expiresAt: v.number(),
    consumedAt: v.optional(v.number()),
    consumedDeviceId: v.optional(v.string()),
  })
    .index("by_child", ["childId"])
    .index("by_codeHash", ["codeHash"])
    .index("by_creator", ["createdByGuardianId"])
    // Retention sweep (retention.ts): a consumed code is past its expiry too.
    .index("by_expires", ["expiresAt"]),

  // QR / short-code sign-in for a signed-out web or desktop client — the
  // "scan this with your phone" pattern, and the third member of this
  // short-lived-code family. Deliberately its OWN table rather than a
  // `purpose` flag on `pairingCodes`, for the same reason `releaseCodes` is
  // separate: a missed purpose-check must never be the thing standing between
  // a family pairing code and a full account sign-in.
  //
  // Unlike the two tables above, a row here starts out belonging to NOBODY —
  // the desktop that created it is anonymous until some phone approves it —
  // so there is no `childId`/`by_creator` to hang account-teardown or a
  // "supersede the old one" rule on. Two consequences:
  //   * `auth.purgeUser` can only ever clean up the `by_approver` side (a row
  //     this user approved for one of their OWN other devices); an
  //     unapproved row belongs to no account there is to purge.
  //   * nothing else in this app naturally reaps an abandoned row, so — unlike
  //     pairing/release codes — this table gets a real cron sweep on
  //     `expiresAt`. See `deviceLogin.gcExpiredDeviceLoginRequests`.
  //
  // Two secrets, not one, protecting two different surfaces of the same
  // pending row:
  //   `requestId` — high-entropy, minted by the SERVER, carried inside the QR
  //                 payload. Stored in the clear: it names an anonymous
  //                 request rather than proving anything about an account, and
  //                 the desktop that will read it back already holds it —
  //                 hashing would only defend a database dump, which this
  //                 single self-hosted deployment gets nothing from.
  //   `codeHash`  — the human-typeable fallback, minted on the DESKTOP the
  //                 same way a guardian mints a pairing code, and hashed
  //                 before it ever reaches this table. Six digits is
  //                 guessable, so every lookup by `codeHash` — not by
  //                 `requestId` — runs behind the same failed-attempt
  //                 throttle `auth.login` uses (see `deviceLoginKey` in
  //                 deviceLogin.ts).
  //
  // `status` is "pending" → "approved" | "denied", and "approved" →
  // "consumed" the instant the desktop collects its session
  // (`exchangeDeviceLoginRequest`). There is no stored "expired" status —
  // `expiresAt` is checked at every read/write that matters instead, the same
  // way `redeemPairingCode` checks it inline rather than needing a sweep to
  // stay correct in the meantime. Kept short (a few minutes): this is a
  // "someone is standing at their computer right now" flow, not a code read
  // aloud over a phone call.
  //
  // The finished session (`userId`/`username`/`name`) is deliberately NOT a
  // field here and never rides on the status a subscribed query returns —
  // only `exchangeDeviceLoginRequest` hands it out, once, to whoever holds
  // `requestId`. A polled/subscribed query is something a shoulder-surfer's
  // screenshot or an open devtools tab can see for free; a separate guarded
  // exchange call is not.
  deviceLoginRequests: defineTable({
    requestId: v.string(),
    codeHash: v.string(),
    status: v.string(), // "pending" | "approved" | "denied" | "consumed"
    // OS/browser string the requesting client sent up front, shown to the
    // phone at approval time — the whole of this feature's phishing
    // resistance rests on a person actually reading this before tapping
    // Approve, so it is the one piece of information every read of a pending
    // row carries.
    deviceInfo: v.string(),
    createdAt: v.number(),
    expiresAt: v.number(),
    approvedByUserId: v.optional(v.id("users")),
    approvedAt: v.optional(v.number()),
    // E2EE device link (e2ee.html 8.2): the new device's HPKE public key and
    // nonce (also carried in the QR, so the server cannot swap them) and the
    // approver's HPKE-sealed {ASK, AK}. Deleted with the row by the 3-minute sweep.
    newDeviceHpkePublic: v.optional(v.bytes()),
    newDeviceNonce: v.optional(v.bytes()),
    sealedTransfer: v.optional(v.bytes()),
    // A device link from an already signed-in device (deviceLogin.createLinkRequest):
    // approvable like a login, but never exchangeable for a session.
    linkOnly: v.optional(v.boolean()),
  })
    .index("by_requestId", ["requestId"])
    .index("by_codeHash", ["codeHash"])
    // Account teardown: sign-ins this user approved for one of their own
    // other devices.
    .index("by_approver", ["approvedByUserId"])
    // The cron sweep's only access path — see the class comment above.
    .index("by_expiresAt", ["expiresAt"]),

  // Standing grants. One row is both the request AND, once approved, the
  // grant — revoking is a status flip, so the whole audit trail stays in one
  // place.
  //
  // Two kinds:
  //   "joinRoom" — raised by the child, decided by a guardian.
  //   "contact"  — the whitelist. Created already-approved by a guardian, and
  //                consulted by `initialStageFor` to SKIP that guardian's hop
  //                in the relay. It is a pre-approval, not a friendship: the
  //                other person still has to accept.
  approvalRequests: defineTable({
    childId: v.id("users"),
    kind: v.string(),   // "joinRoom" | "contact"
    status: v.string(), // "pending" | "approved" | "denied" | "revoked"
    targetRoomId: v.optional(v.id("rooms")),
    targetUserId: v.optional(v.id("users")),
    note: v.optional(v.string()), // the child's "why I want this"
    createdAt: v.number(),
    decidedAt: v.optional(v.number()),
    decidedByGuardianId: v.optional(v.id("users")),
  })
    .index("by_child_status", ["childId", "status"])
    .index("by_child_room", ["childId", "targetRoomId"])
    .index("by_child_user", ["childId", "targetUserId"])
    // Account teardown: rows where the departing user is the person being
    // asked about, or the guardian who ruled on one.
    .index("by_target_user", ["targetUserId"])
    .index("by_decider", ["decidedByGuardianId"])
    // Room teardown: the rows asking about a room that is going (SET NULL on
    // decided ones, delete pending ones). See `referenceRules.ts`.
    .index("by_target_room", ["targetRoomId"])
    // Retention sweep (retention.ts): denied and revoked rows only. Approved
    // rows are live permissions and are never ranged over.
    .index("by_status_decided", ["status", "decidedAt"]),

  blocks: defineTable({
    userId: v.id("users"),         // who is doing the blocking
    blockedUserId: v.id("users"),  // who is blocked
    createdAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_pair", ["userId", "blockedUserId"])
    // Account teardown: a block survives its author otherwise, leaving the
    // blocked party invisible to a ghost.
    .index("by_blocked", ["blockedUserId"]),

  reports: defineTable({
    // Nulled out — not deleted — when the reporter deletes their account.
    // A report is a moderation record, so it outlives the person who filed
    // it; leaving the id dangling instead would point at a nonexistent user.
    reporterId: v.optional(v.id("users")),
    targetType: v.string(),  // "user" | "message" | "room"
    targetId: v.string(),    // string-encoded id; resolved by targetType
    reason: v.string(),
    note: v.optional(v.string()),
    createdAt: v.number(),
    // "open" until a moderator acts: "actioned" (message removed or user
    // banned) or "dismissed". Older rows may say "resolved"/"rejected".
    status: v.optional(v.string()),
    // "user" for a report a person filed, "filter" for one the text filter
    // filed on its own (`moderationCore.fileFilterHit`). Absent = "user".
    source: v.optional(v.string()),
    // Resolved at filing time so a moderator's action never has to re-derive
    // who or what was meant from `targetType`/`targetId`: the person reported
    // (the sender, for a message), the message itself, and where it happened.
    reportedUserId: v.optional(v.id("users")),
    messageId: v.optional(v.id("messages")),
    roomId: v.optional(v.id("rooms")),
    // The card Monkey Reporter posted for this report, in the moderation room.
    cardMessageId: v.optional(v.id("messages")),
    // The reported content as it was when it was reported, so deleting the
    // account, the message, the moment or the comment cannot erase the
    // evidence. Staff-only (`moderation.reportEvidence`); lives and dies with
    // the report (24-month retention, `users.gcExpiredReports`).
    evidence: v.optional(
      v.object({
        kind: v.string(), // "message" | "moment" | "comment" | "filter"
        text: v.optional(v.string()), // the words, up to 4000 characters
        authorName: v.optional(v.string()),
        authorUsername: v.optional(v.string()),
        contentType: v.optional(v.string()), // message type, or moment media kind
        contentAt: v.optional(v.number()), // when the content was posted
        fileName: v.optional(v.string()),
        mimeType: v.optional(v.string()),
        capturedAt: v.number(),
      }),
    ),
    // The reported media, held by the report's own `fileRefs` rows so the file
    // outlives the content; released when the report expires.
    evidenceMediaStorageId: v.optional(v.id("_storage")),
    evidencePosterStorageId: v.optional(v.id("_storage")),
    // What a moderator did, by whom and when. See `moderation.ts`.
    action: v.optional(v.string()), // "removeMessage" | "ban" | "unban" | "dismiss"
    actionedBy: v.optional(v.id("users")),
    actionedAt: v.optional(v.number()),
  })
    .index("by_reporter", ["reporterId"])
    .index("by_target", ["targetType", "targetId"])
    // Every card about one person, to flip their Ban/Unban row on a ban.
    .index("by_reportedUser", ["reportedUserId"])
    // Retention sweep only. Reports used to be kept forever, which is a weak
    // answer under GDPR Art. 13(2)(a) and is not one the amended COPPA Rule
    // permits at all for a service children use — it requires a published
    // retention policy and forbids holding children's data indefinitely.
    // The published period is 24 months; see users.gcExpiredReports.
    .index("by_createdAt", ["createdAt"]),

  // Problem reports — the "Report a problem" screen, NOT the moderation
  // `reports` table above. Different thing entirely: this is a bug report about
  // the app, that one is a complaint about a person.
  //
  // Holds no content on purpose. The report itself is delivered as a chat
  // message (see problemReports.ts) and that message IS the record; duplicating
  // the text, the device facts and the log here would mean a second copy of a
  // child's screenshot living in a table nobody reads, with its own retention
  // problem. What is left is exactly the throttle key and an audit trail.
  problemReports: defineTable({
    // The device, not the account, because the throttle has to work for a
    // signed-out reporter too — and because one person with two accounts is
    // still one person hammering the inbox.
    deviceId: v.string(),
    // Absent when nobody was signed in. Nulled the same way `reports` does it
    // if the account later goes away.
    reporterId: v.optional(v.id("users")),
    createdAt: v.number(),
    // The delivered text message. Absent only if delivery was skipped.
    messageId: v.optional(v.id("messages")),
  })
    // Serves the rate limiter, which asks one question: how many reports has
    // THIS device filed since a cutoff. Compound so the answer is a bounded
    // index range rather than a scan of every report ever filed.
    .index("by_device_createdAt", ["deviceId", "createdAt"])
    // Account deletion, which tombstones `reporterId` the same way it does on
    // `reports`. Exists only so that sweep is an index range and not a full
    // table scan on every account deletion.
    .index("by_reporter", ["reporterId"])
    // Retention sweep only, and load-bearing for the same reason the identical
    // index on `reports` is: nothing else ever deletes one of these rows, so
    // without the job that reads this index the table is an append-only ledger
    // of device identifiers. See problemReports.gcExpiredReports.
    .index("by_createdAt", ["createdAt"]),

  messages: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    // Per-room sequence number, assigned by the `messages` insert hook
    // (`dbHooks.ts`) from `rooms.lastSeq`; never reused, so a deleted message
    // leaves a hole that `messageGaps` accounts for. Unindexed (R13).
    seq: v.optional(v.number()),
    content: v.string(),
    createdAt: v.number(),
    edited: v.optional(v.boolean()),
    // When the author last edited this message (see `messages.editMessage`).
    // Server-minted like `createdAt`, and separate from it on purpose:
    // `createdAt` orders the transcript and anchors the edit window, so
    // overwriting it would let a message drift down the room and re-open its
    // own window. `edited` stays a plain boolean beside it because every
    // pre-edit client already round-trips that field and renders nothing for
    // it — the timestamp is for the long-press detail view, the boolean is
    // for the stamp.
    editedAt: v.optional(v.number()),
    // Rich-text runs over `content` — bold, italic, spoiler, an explicit
    // link, and friends. A sidecar array of {start, end, type, url?} spans
    // (UTF-16 code-unit offsets into `content`) rather than markup in the
    // string, for the same reasons `mentions` below stores ids beside the
    // text instead of `<@id>` tokens: `content` is reused verbatim as the
    // push body, as `rooms.lastMessage` and as `replyToPreview.contentPreview`,
    // and markup would leak syntax into all three. A client that predates the
    // feature renders the plain text untouched — unknown fields afford
    // nothing. Validated and clamped server-side by `sanitizeFormatting`;
    // present or absent, never `[]` (the sparse-field rule below).
    formatting: v.optional(
      v.array(
        v.object({
          start: v.number(),
          end: v.number(),
          type: v.string(),
          url: v.optional(v.string()),
        })
      )
    ),
    // New fields
    // "text" | "image" | "video" | "videoNote" | "audio" | "file" | "url"
    // | "system" | "location" | "liveLocation" | "poll" | "checklist" | "event"
    //
    // The last three are interactive messages, whose body lives in
    // `messageInteractions` rather than here — see that table's header for why.
    // `content` on such a row is the question, the checklist title or the event
    // name, which is what makes every denormalized copy of it below correct
    // without any of them knowing what a poll is.
    type: v.optional(v.string()),
    mediaStorageId: v.optional(v.id("_storage")),
    // Pixel size of `mediaStorageId`, recorded by the sender who already holds
    // it. A photo bubble lays out at the picture's own ratio, and without this
    // the receiver can only learn that ratio by decoding the file — i.e. one
    // frame *after* it has already laid the bubble out at a guess. Optional
    // because every message sent before this field existed has neither, and
    // those fall back to a client-side measurement cache.
    mediaWidth: v.optional(v.number()),
    mediaHeight: v.optional(v.number()),
    // Documents (`type: "file"`). Convex storage keeps none of these: a stored
    // blob is a UUID with no name, no declared type and no extension, served
    // from a URL that carries no `Content-Disposition`. So unlike `mediaWidth`
    // above — an optimisation for a bubble that would otherwise measure the
    // picture itself — these are the only record that exists. Without them a
    // received document can be downloaded but not identified, named or opened
    // by anything that dispatches on file type.
    //
    // `mimeType` is derived from the name by the SENDER (see
    // `mimeTypeForFileName`) rather than taken from its file picker, which
    // omits it entirely on most Android providers and flattens it to
    // `application/octet-stream` on web.
    fileName: v.optional(v.string()),
    fileSize: v.optional(v.number()),
    mimeType: v.optional(v.string()),

    // ── The room's shared-content browser ───────────────────────────────────
    //
    // Which tab of "shared content" this message belongs in: "media" (a photo
    // or a video), "file", or "voice". Written at send time, and UNSET — not
    // set to "none" — on everything that belongs in no tab: text, system rows,
    // every view-once photo, and any attachment whose upload never produced a
    // storage id (`chat_repository` posts an image-typed message with no blob
    // when its retained-bytes cap refuses one; bucketing that would render a
    // grid tile that can never load).
    //
    // Unset rather than a sentinel because Convex has no sparse indexes but
    // `eq()` never matches an absent field. The excluded rows are therefore not
    // filtered out of the scan, they are outside it — the same trick, and the
    // same reasoning, as `viewOnceLive` below. That is also what keeps a
    // view-once photo out of the gallery structurally rather than by a check
    // somebody has to remember to write.
    galleryBucket: v.optional(v.string()),

    // Whether this message carries at least one URL — in `content` itself
    // (see `LINK_PATTERN` in messages.ts) or as a `formatting` link entity —
    // decided by the server at send and edit time so the LINKS tab can range
    // over history instead of re-parsing every message it has never loaded.
    //
    // Set to `true` or left absent, never written `false` — for the index
    // reason above. The URLs themselves are deliberately NOT stored: they
    // would duplicate `content` on a row that `messages:list` re-sends to
    // every member on every reaction change, and a client-supplied copy would
    // let a message render a tappable URL that appears nowhere in its text.
    // The tab already receives `content` and re-derives with the real
    // `UrlDetector`.
    hasLink: v.optional(v.boolean()),
    // E2EE rows (docs/design/e2ee.html 6.2): the payload lives on the row itself so
    // hand-written message deletion needs no side-table cleanup (rule E4).
    // `mlsGroupId` is a softRef (no index; groups are deleted only with their room).
    e2ee: v.optional(v.literal(1)),
    ct: v.optional(v.bytes()),
    mlsGroupId: v.optional(v.id("mlsGroups")),
    epoch: v.optional(v.number()),
    frank: v.optional(v.bytes()),

    // Link preview built ONCE by the sender (title, description, site name),
    // so no recipient ever fetches the linked page and leaks their IP to it.
    // The picture is `posterStorageId` on the same row: the strong file field
    // already carries refs, quotas, the reaper and deletion, so this adds no
    // new reference rule. Text rows only; `send` caps every string and drops
    // the preview (and releases the image) when the text no longer holds the
    // url, which is what `editMessage` does on an edit that removes the link.
    linkPreview: v.optional(
      v.object({
        url: v.string(),
        title: v.optional(v.string()),
        description: v.optional(v.string()),
        siteName: v.optional(v.string()),
      })
    ),

    // Playing time of an audio or video attachment, in milliseconds, when the
    // sender could measure it. Lets a list row show "0:42" without fetching
    // and decoding the media first — the same argument as `mediaWidth`.
    mediaDurationMs: v.optional(v.number()),

    // A still frame of a video, uploaded alongside it as a second blob.
    //
    // Extraction is Android/iOS only, so this is absent on every video sent
    // from web or desktop and on all history. That is permanent, not a
    // migration state — the grid's play-glyph tile is the real fallback, not a
    // placeholder waiting to be filled in.
    //
    // Not written on an armed send, with one exception. A view-once video's
    // poster is a still of the thing whose entire promise is that it leaks
    // nothing, and for a video note that still is the sender's face, so
    // `messages:send` deletes a poster that arrives with an armed send rather
    // than storing it. The exception is a video note's MICRO poster: at most
    // `VIEW_ONCE_POSTER_MAX_BYTES` (2048) by storage metadata, which the
    // client makes a blurred JPEG of at most 16x16 px for the sealed bubble's
    // dust layer. That reveals colours, not a face, so it is stored and served.
    // Locks behind the send check: `sanitizeViewOnce` strips any other armed
    // poster, `files:getFileUrl` re-checks the size before serving a poster
    // whose message is armed (via `by_poster` below), and the burn deletes the
    // poster alongside the media.
    posterStorageId: v.optional(v.id("_storage")),

    // ── GIFs and stickers (`type: "gif"` / `type: "sticker"`) ───────────────
    //
    // `mediaSource` says where the picture lives: "klipy" (a GIF or sticker
    // from the KLIPY catalogue) or "pack" (one of our own sticker packs).
    //
    // KLIPY media is NEVER copied into storage. Its API terms forbid storing,
    // mirroring or proxying the files, so the row carries the URL exactly as
    // the API returned it and every client loads it straight from KLIPY's CDN.
    // `messages:send` refuses any host outside KLIPY's allowlist, which is what
    // stops this field from becoming a way to plant an arbitrary URL (a
    // tracking pixel, say) in somebody else's transcript.
    //
    // `mediaUrl` is the animated rendition; `mediaPreviewUrl` a small one for
    // reply thumbnails. `mediaRef` is KLIPY's slug, which its report and share
    // endpoints key on.
    mediaSource: v.optional(v.string()),
    mediaUrl: v.optional(v.string()),
    mediaPreviewUrl: v.optional(v.string()),
    mediaRef: v.optional(v.string()),
    // Pack stickers. The server copies the storage id and size off the
    // `stickers` row at send time; the client only names the sticker.
    //
    // A field of its own rather than `mediaStorageId`, and deliberately so: the
    // blob belongs to the PACK, and every message-teardown path
    // (`releaseMessageBlobs`, the view-once burn, account deletion) deletes
    // whatever `mediaStorageId` points at. One deleted sticker message would
    // otherwise take the sticker away from everybody.
    stickerId: v.optional(v.id("stickers")),
    stickerStorageId: v.optional(v.id("_storage")),
    // "lottie" or "image". Pack stickers can be either; KLIPY is always image.
    stickerFormat: v.optional(v.string()),

    // A `gameMove` row: one move of an async (turn by turn) chat game,
    // written by `matches:move`. The position AFTER the move rides along, so
    // the bubble draws its board from the row alone, with no per-bubble
    // subscription to the game. `seq` is the game's seq after the move.
    gameMove: v.optional(
      v.object({
        matchId: v.id("matches"),
        game: v.string(),
        seq: v.number(),
        seat: v.number(),
        move: v.string(),
        state: v.string(),
      })
    ),

    expiresAt: v.optional(v.number()),       // Unix ms timestamp — set for Chamber of Secrets rooms
    // Vanish mode: `createdAt + 24h`, stamped at insert when the room is in
    // vanish mode or is a secret room on the "seen" clock. The hard deadline;
    // the message may die sooner once everyone it was sent to has seen it.
    // Never set together with `expiresAt`. See vanish.ts.
    vanishUntil: v.optional(v.number()),
    // Whispers (docs/design/whispers.html): the people besides the author who
    // may see this message. Sorted, 1 to 32 ids, never patched after insert.
    // A whisper has NO `seq` (so room-wide unread never counts it), no
    // `galleryBucket` and no `hasLink` (so no tab or count holds it), and never
    // moves `rooms.lastMessage*`. Every reader goes through
    // `whisperCore.canSeeMessage`; `whisperGate.test.ts` pins that.
    whisperTo: v.optional(v.array(v.id("users"))),
    // Reply support. `replyToId` points at the parent message; `replyToPreview`
    // is a denormalized snapshot of that parent taken at send time so the
    // inline tether keeps rendering even after the parent is deleted/expired
    // (sentinel: contentPreview === "__DELETED__").
    replyToId: v.optional(v.id("messages")),
    replyToPreview: v.optional(
      v.object({
        senderId: v.id("users"),
        contentPreview: v.string(),
        type: v.string(),
        mediaStorageId: v.optional(v.id("_storage")),
        // A thumbnail for a quoted GIF or sticker, which has no
        // `mediaStorageId` to show. KLIPY's preview URL, or the pack sticker's
        // blob.
        mediaUrl: v.optional(v.string()),
        stickerStorageId: v.optional(v.id("_storage")),
        stickerFormat: v.optional(v.string()),
        // Set when the reply is to a whole album rather than one of its
        // photos: how many items it held. The parent is then the album's
        // first message, and the tether reads "4 items" with a stack.
        albumCount: v.optional(v.number()),
        // The parent was a spoiler photo or video (`messages.mediaSpoiler`),
        // so the tether's thumbnail is drawn blurred. Absent otherwise.
        mediaSpoiler: v.optional(v.boolean()),
      })
    ),
    // The album this message was sent in: one id shared by every photo and
    // video of one send, generated by the sending client. The client stacks
    // an album by it exactly, rather than guessing from timing; a reply or a
    // reaction to the whole album is addressed through the album's first
    // message (see `replyToPreview.albumCount`, `reactions.album`).
    albumId: v.optional(v.string()),
    // Thread membership, denormalized at send time: the id of the message at
    // the top of this reply chain. Set ONLY on replies — a root message has
    // no `rootId`, so a thread is `{root} ∪ {m : m.rootId === root._id}`.
    //
    // This exists purely so threads can be *paged*. Deriving a thread by BFS
    // over `by_replyTo` produces a set that can't be split into pages: the
    // cap truncates in BFS order but the result renders in time order, so
    // page N+1 is not a prefix-extension of page N and newly-loaded messages
    // land in the middle of the list. `by_root_time` makes a thread page a
    // plain time-ordered range scan, exactly like `by_room_time` does for a
    // room. Never written without `replyToId` — see `messages:send`.
    rootId: v.optional(v.id("messages")),

    // ── @-mentions ──────────────────────────────────────────────────────────
    //
    // `content` keeps the literal `@handle` the sender typed; this array names
    // who those handles resolved to. The text is NOT rewritten into `<@id>`
    // markup the way Slack does it, because this table keeps four denormalized
    // copies of `content` and two of them are byte slices that would cut such a
    // token in half: `rooms.lastMessage` (100 chars), the push body,
    // `replyToPreview.contentPreview` (140 chars), and the clipboard. Literal
    // text needs no resolver in any of them, and a client too old to know about
    // mentions renders a readable sentence rather than a raw id.
    //
    // The username is stored ALONGSIDE the id, denormalized exactly like
    // `replyToPreview` above it, so rendering a mention needs no roster at all.
    // That matters in three places a live member list isn't available: history
    // containing someone who has since left the room, the thread overlay, and a
    // cold boot off the disk cache.
    //
    // Handles ARE mutable — `users.applyUsernameChange` exists — but this array
    // still cannot drift, and the reason is subtler than immutability. It is
    // frozen in the same write as the `content` it anchors to, so the two age
    // as ONE: the reader matches this snapshot against that text, never against
    // the live roster (see `MentionDetector` and `ChatMessage.mentionHandles`).
    // A rename leaves both halves alone and the old message keeps highlighting,
    // still routing on `userId`. What a rename does cost is that a much older
    // message shows a handle its owner has since given up — which is the honest
    // rendering of what was actually typed, and the same thing that already
    // happens when an account is deleted and its handle re-registered.
    //
    // Rebuilt server-side on every send: the client sends ids, the server says
    // what they are called. `messages:send` keeps only current members of the
    // room, drops the sender's own id, de-duplicates, caps the count, and
    // requires the handle to actually appear in `content` — otherwise "hi"
    // could ping twenty people. Left undefined rather than `[]` when nothing
    // survives, so the field stays sparse; nothing queries it, so it has no index.
    mentions: v.optional(
      v.array(
        v.object({
          userId: v.id("users"),
          username: v.string(),
        })
      )
    ),
    // `@everyone`. A flag rather than an expanded roster: membership changes
    // between send and read, and a snapshot would notify people who have since
    // left while missing people who have since joined.
    mentionsEveryone: v.optional(v.boolean()),

    // ── View-once media ─────────────────────────────────────────────────────
    //
    // Photos, videos, voice messages and video notes. Armed by the sender in
    // the pre-send editor or the recorder; nothing here depends on the type,
    // except that an armed voice message or video note keeps its
    // `mediaDurationMs` (the sealed bubble shows how long it is, as Telegram's
    // does) where every other armed kind drops it. The promise is that the blob
    // leaves the server once every recipient has opened it (or after
    // `viewOnceDeadline`), while THIS ROW SURVIVES as a greyed ghost bubble so
    // the transcript keeps its shape.
    //
    // The enforcement is not in the bubble — it is in the read path. Every
    // query that returns messages strips `mediaStorageId` from a view-once row
    // (see `sanitizeViewOnce` in messages.ts), because `files:getFileUrl` is a
    // public query and, on a self-hosted deployment, hands back an unsigned
    // URL with no expiry. A client that learns the id has the picture forever,
    // whether or not it ever called `openViewOnce`.
    viewOnce: v.optional(v.boolean()),
    // Eligible recipients (members other than the sender) snapshotted at send
    // time, and how many of them have opened it. A counter rather than a
    // per-open member scan: the room's roster is walked once on send instead
    // of once per open, which matters on the box crons.ts:6-13 describes.
    viewOnceRecipients: v.optional(v.number()),
    viewOnceViewCount: v.optional(v.number()),
    // True when the message was armed in its sender's own Saved Messages room
    // (`dm:self:<senderId>`, nobody else in it) and the sender was therefore
    // counted as its one recipient. It is the only thing that lets the sender
    // open their own view-once message (`openViewOnce`), and it is decided
    // once, at send, so a later roster or name change cannot hand a sender a
    // reopen path in any other room. Absent everywhere else.
    viewOnceSelf: v.optional(v.boolean()),
    // Set when the blob is gone. The client renders the ghost off this.
    viewOnceBurnedAt: v.optional(v.number()),
    // Hard deadline — burn even if somebody never opens it.
    viewOnceDeadline: v.optional(v.number()),
    // True exactly while the blob still exists; UNSET (not `false`) on burn.
    //
    // This is what the repair sweep ranges over, and it is a separate field
    // from `viewOnce` for a reason worth stating: Convex orders `undefined`
    // ahead of every number, so a scan of `lt("viewOnceDeadline", now)` matches
    // rows whose deadline has been cleared just as readily as rows that are
    // genuinely overdue. Keyed on `viewOnce` alone, every photo ever burned
    // would pile up at the head of the index and the sweep's row budget would
    // be spent re-skipping them long before it reached anything due. Keying on
    // a flag that is *removed* on burn takes those rows out of the bucket
    // altogether, because `eq(true)` never matches an absent field.
    viewOnceLive: v.optional(v.boolean()),

    // ── Media spoiler ───────────────────────────────────────────────────────
    //
    // A photo or video sent "as a spoiler", as Telegram does: recipients see
    // it blurred under spoiler dust until they tap. The media equivalent of a
    // `spoiler` formatting run, and like that one it is a promise about
    // presentation, not about access — the blob, its size and its storage id
    // all travel exactly as for any other photo. Nothing is withheld on the
    // read path, which is the line between this and `viewOnce` above: a
    // spoiler hides the picture until a tap, view-once hides it after one.
    // Both may be set; the view-once rules then govern everything they cover.
    //
    // Written only as `true`, and only on an `image` or `video` that has a
    // blob (`messages:send` drops it for every other kind), so the field
    // stays sparse and an older client that never heard of it just shows the
    // photo. Carried by forwarding and by `replyToPreview.mediaSpoiler`, so a
    // quote of a spoiler photo can blur its thumbnail too. No index: nothing
    // queries by it.
    mediaSpoiler: v.optional(v.boolean()),

    // Idempotency key, minted by the sender before the first attempt and reused
    // verbatim on every retry of that same message. `messages:send` returns the
    // existing row instead of writing a second one when it sees a repeat.
    //
    // Needed because "did this send happen?" is genuinely unanswerable from the
    // client. A socket that dies between the server committing and the ack
    // arriving leaves the sender with a failed-looking message that in fact
    // landed, and every recovery path — the user tapping retry, the reconnect
    // sweep, the native client's own `resend_ongoing_queries_mutations` — then
    // sends it again. Without a key each of those is a new row.
    //
    // Optional because every message written before this field existed has
    // none, and Convex has no sparse indexes: `eq("clientId", <string>)` never
    // matches a row where it is absent, so those are simply invisible to the
    // dedupe lookup, which is the correct behaviour and needs no backfill.
    clientId: v.optional(v.string()),

    // `true` while any `reactions` row points at this message — a cache of
    // "`reactions.by_message` is non-empty". Set by `reactions.addReaction`
    // in the same transaction as the row it inserts, cleared (to `false`) by
    // `removeReaction` when the last one goes. Never written on insert: a
    // message starts with no reactions, and absent already says so.
    //
    // Exists for the read path. Every transcript query (`list`, `listBefore`,
    // `listAfter`, `listAround`, `getThreadPage`) used to do one indexed
    // `reactions` read PER MESSAGE it returned, and `list` is a subscription
    // that re-runs for every viewer on every send: a hundred index reads to
    // discover, nearly every time, that nobody had reacted to anything. With
    // the flag, `messages.reactionsFor` reads only for `true` rows and the
    // query costs its one range scan.
    //
    // The invariant is one-directional on purpose: `true` means "look", and
    // anything else means "there are none". A stale `true` (the clear-back
    // somehow missed) is harmless — one wasted read. A missing `true` would
    // HIDE reactions, so the flag is set in the same transaction as the
    // reaction, and `migrations.backfillHasReactions` walks the `reactions`
    // table once to set it on every message that already had some. That walk
    // touches only messages with reactions — a few hundred rows, not the
    // whole table — which is what keeps the backfill from writing a fresh
    // revision of every message on a box where every byte of disk is paid for
    // twice over in swap.
    hasReactions: v.optional(v.boolean()),

    // ── Location sharing ────────────────────────────────────────────────────
    //
    // Two message types share these: `"location"` (one fix, frozen at send
    // time) and `"liveLocation"` (the same fields, patched in place as the
    // sharer moves). Deliberately ONE row that gets patched rather than a
    // `liveLocationPoints` side table appended to:
    //
    //  * `messages:list` is already a live subscription that returns rows
    //    verbatim, so patching the row IS the delivery mechanism. A side table
    //    would need a second subscription per visible share.
    //  * A breadcrumb trail is a location HISTORY. Keeping only the newest fix
    //    means the thing the sharer stops sharing actually stops existing —
    //    where they were an hour ago is not recoverable from the transcript.
    //  * Cost: an 8-hour share is ~320 patches to one row rather than ~320
    //    inserts plus the sweep that would have to delete them, on the box
    //    crons.ts:6-13 describes.
    //
    // The trade-off, stated so nobody has to rediscover it: there is no
    // "replay the route" feature available without a schema change.
    latitude: v.optional(v.number()),
    longitude: v.optional(v.number()),
    // Horizontal accuracy in metres as the device reported it. The bubble draws
    // an accuracy ring from this, and refuses to draw one when it is absent
    // rather than inventing a radius — a fix from a laptop's Wi-Fi lookup can
    // be a kilometre wide and claiming otherwise would be a lie about how well
    // this locates somebody.
    locationAccuracyM: v.optional(v.number()),

    // ── Live shares only ────────────────────────────────────────────────────
    //
    // When the share stops on its own. THE authority — the client is never
    // trusted to end its own share, because a client that is force-quit,
    // crashes, or loses its battery would otherwise broadcast forever. See
    // `expireLiveLocation`.
    liveExpiresAt: v.optional(v.number()),
    // When `latitude`/`longitude` were last written. Lets a viewer distinguish
    // "stationary" from "the sharer's phone stopped talking to us", which are
    // very different things to show on a map and indistinguishable without it.
    liveUpdatedAt: v.optional(v.number()),
    // Set when the share ends — early by the sharer, or on its own at
    // `liveExpiresAt`. Presence of this is what the bubble's expired state
    // reads; the coordinates are deliberately left in place so the transcript
    // still says where the person was when it ended, exactly as a static share
    // would. Nothing new is disclosed by that: every one of those fixes was
    // already delivered to this room while the share was running.
    liveEndedAt: v.optional(v.number()),
    // True exactly while the share is running; UNSET (not `false`) when it
    // ends. Identical mechanism and identical reasoning to `viewOnceLive`
    // above — see `by_liveLocation_live_expiry`.
    liveShareLive: v.optional(v.boolean()),

    // A report card in the moderation room: which `reports` row it stands for,
    // and whether there is a message / a person on it to act on. Server-made
    // only (`moderationCore.ts`); the client shows moderator actions on a
    // message carrying this, in a room whose slug grants `canModerate`, and
    // `moderation.ts` re-checks the caller against the staff list regardless.
    moderationCard: v.optional(
      v.object({
        reportId: v.id("reports"),
        hasMessage: v.boolean(),
        // A reported moment or comment that can still be removed
        // (`moderation.act` "removeContent"). Absent on older cards and on
        // message/user cards; false once it is gone.
        hasContent: v.optional(v.boolean()),
        hasUser: v.boolean(),
        // Whether that person is banned right now, so the card offers Ban or
        // Unban, never both. Kept current on every card for the person by
        // `moderation.syncCardBanState`. Absent on cards posted before it.
        userBanned: v.optional(v.boolean()),
      })
    ),
  })
    // No standalone `by_room` — every call site ranges by time too, so
    // `by_room_time` alone serves both as a prefix scan on `roomId` and as
    // the time-ordered read; a narrower index would only add write cost.
    .index("by_room_time", ["roomId", "createdAt"])
    // Vanish mode: both deaths (seen-by-everyone and the 24h deadline) are a
    // range on this. `vanishUntil` is unset on every normal message and unset
    // sorts LOWEST, so every range MUST be bounded below with gt(…, 0).
    .index("by_room_vanish", ["roomId", "vanishUntil"])
    // The dedupe lookup. Scoped by sender as well as room so a client can only
    // ever collide with — or discover — its own keys.
    .index("by_room_user_client", ["roomId", "userId", "clientId"])
    .index("by_replyTo", ["replyToId"])
    .index("by_root_time", ["rootId", "createdAt"])
    // Album size within one room (the send path's reply-to-album count). The
    // only album index: a global `by_album` had no reader and cost a write on
    // every message (removed 2026-11-06, handbook D2).
    .index("by_room_album", ["roomId", "albumId"])
    // Account teardown walks every message a user ever sent.
    .index("by_user", ["userId"])
    // The expired-view-once sweep. `viewOnceLive` MUST lead: Convex has no
    // sparse indexes and orders `undefined` before every number, so a lone
    // `q.lt("viewOnceDeadline", now)` would range-scan every message in the
    // deployment — precisely the >1s mutation crons.ts warns about. With the
    // boolean in front the scan is `q.eq("viewOnceLive", true).lt(...)`, which
    // touches only armed photos whose file is still there.
    .index("by_viewOnce_live_deadline", ["viewOnceLive", "viewOnceDeadline"])
    // The overdue-live-share repair sweep, and the same shape as the line
    // above for the same reason: `liveShareLive` MUST lead, because it is
    // absent on every message in the deployment except the handful of shares
    // running right now. Scanned as `q.eq("liveShareLive", true).lt(...)`.
    //
    // A repair sweep and not the mechanism. Each share gets its own
    // `ctx.scheduler.runAt` at send time (see `messages:send`); this only
    // catches shares whose schedule was lost, which matters more here than it
    // does for a view-once photo — a share that fails to expire keeps
    // broadcasting a live position, which is the one failure this feature is
    // not allowed to have.
    .index("by_liveLocation_live_expiry", ["liveShareLive", "liveExpiresAt"])
    // Reverse lookup for `files:getFileUrl`, so it can refuse a storage id
    // belonging to a view-once message. Defence in depth — after sanitizing,
    // no client should be able to name one in the first place.
    .index("by_media", ["mediaStorageId"])
    // The same reverse lookup for a video's poster frame. Without it a poster
    // id was served to anyone who named it: `getFileUrl` could see neither the
    // owning message's room nor whether it was armed. Absent on almost every
    // row, which costs nothing here — the lookup is always `eq(<an id>)`, and
    // `undefined` never matches one.
    .index("by_poster", ["posterStorageId"])
    // The shared-content browser, one page per tab. `galleryBucket` leads for
    // the same reason `viewOnceLive` does: it is absent on the overwhelming
    // majority of rows, and Convex orders `undefined` before every string, so
    // the excluded messages form a contiguous prefix of each room's range that
    // `eq(roomId).eq(bucket)` never enters. A bare `by_room_time` scan filtered
    // in JS would instead read a whole transcript to find a dozen photos.
    .index("by_room_bucket_time", ["roomId", "galleryBucket", "createdAt"])
    // The LINKS tab. Same shape, same reasoning.
    .index("by_room_link_time", ["roomId", "hasLink", "createdAt"]),

  // ── Scheduled messages ────────────────────────────────────────────────────
  //
  // Messages the sender wrote now and asked to be delivered later. A STAGING
  // table rather than a `visible: false` flag on `messages`, and that is the
  // load-bearing decision: `messages:list` is a live subscription that hands
  // every row it finds to every member of the room, and the ten-odd other read
  // paths (`listBefore`, `listAround`, the shared-content buckets, the LINKS
  // tab, `getReadState`, `badges.unreadForRoom`, search) each range over the
  // same table. A hidden-row flag would have to be learned by all of them, and
  // every one that forgot it would publish the message early — to the one
  // person it must not reach yet.
  //
  // Nothing here is written into `messages` until `scheduledMessages:release`
  // fires, at which point the row is built by the ordinary `send` core with a
  // release-time `createdAt`. Stamping compose time instead would land the
  // message BELOW every recipient's `lastReadAt` cursor — silently already
  // read, and buried mid-transcript (see `badges.unreadForRoom`).
  //
  // Text only, on purpose. An attachment would mean a blob sitting in storage
  // referenced by nothing `files.gcOrphanedFiles` knows how to see, for up to a
  // year; the sweep would reclaim it and the message would send with a dead id.
  scheduledMessages: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    content: v.string(),
    // Absolute instant, ms since epoch, ALWAYS resolved server-side —
    // `schedule` takes either a `delayMs` (which it adds to its own clock) or a
    // wall-clock `sendAt` it range-checks. The stored value is the single
    // source of truth for both the scheduler job and the client's countdown.
    sendAt: v.number(),
    // When the user asked for it, not when it sends. Only used to order the
    // list sheet's ties and to show "scheduled 3 days ago".
    createdAt: v.number(),
    // Whether this row is still waiting to be sent.
    //
    // UNSET rather than written `false` once it leaves the bucket, which is the
    // `viewOnceLive` / `liveShareLive` idiom above and for exactly the same
    // reason: Convex has no sparse indexes and orders `undefined` before every
    // number, so `by_pending_due` can only be scanned cheaply as
    // `q.eq("pending", true).lt("sendAt", now)`. A `false` here would keep
    // every failed row inside the sweep's range forever.
    //
    // Successful releases delete the row outright, so in practice this only
    // ever goes from `true` to absent on a row that FAILED — which is the state
    // the list sheet renders as a retry affordance.
    pending: v.optional(v.boolean()),
    // The composer's context, carried verbatim so the released message is
    // indistinguishable from one sent by hand at that moment. Re-validated at
    // release (the parent may have been deleted, a mentioned member may have
    // left), never trusted from here.
    replyToId: v.optional(v.id("messages")),
    mentionedUserIds: v.optional(v.array(v.id("users"))),
    mentionsEveryone: v.optional(v.boolean()),
    // A scheduled whisper keeps its list and hands it to `sendCore` on release.
    whisperTo: v.optional(v.array(v.id("users"))),
    formatting: v.optional(
      v.array(
        v.object({
          start: v.number(),
          end: v.number(),
          type: v.string(),
          url: v.optional(v.string()),
        })
      )
    ),
    // A scheduled PHOTO. Absent `type` is text — every row written before
    // photos could be scheduled. The blob is uploaded at schedule time, so the
    // picture the sender reviewed is the one that goes out; this row is its
    // only pointer until release, which is why `files.collectReferenced` scans
    // this table and why `cancel` and both purges delete it.
    type: v.optional(v.literal("image")),
    mediaStorageId: v.optional(v.id("_storage")),
    mediaWidth: v.optional(v.number()),
    mediaHeight: v.optional(v.number()),
    viewOnce: v.optional(v.boolean()),
    // Sent "as a spoiler" — see `messages.mediaSpoiler`. Carried into the
    // released message; only ever written as `true`.
    mediaSpoiler: v.optional(v.boolean()),
    // Idempotency key, minted at schedule time and carried into the insert.
    // Required rather than optional: a release job that runs twice — the
    // deployment restarted between the insert and the commit — must find its
    // own row through `messages.by_room_user_client` and return it, exactly as
    // a retried hand-send does. See the head of `messages:send`.
    clientId: v.string(),
    // The `runAt` job this row is waiting on, so `reschedule` and `cancel` can
    // tidy it away. NOT the correctness mechanism — `release` re-reads the row
    // and bails unless `pending` is still true AND `sendAt` still matches what
    // the job was created for, which is what makes a lost `cancel` harmless.
    // Stored because a one-year horizon otherwise accumulates dead jobs.
    jobId: v.optional(v.id("_scheduled_functions")),
    // Why the release was refused, when it was: one of `guardOutgoing`'s thrown
    // strings (a revoked child grant, a room the sender was removed from, a DM
    // block raised after scheduling). There is no client on the line at release
    // time to throw at, so the reason is stored and the row is kept.
    failedReason: v.optional(v.string()),
    failedAt: v.optional(v.number()),
  })
    // The room's own list, and the only index the interactive path uses.
    // Scoped by sender as well as room because a scheduled message is private
    // to its author until it sends — nobody else may enumerate them.
    .index("by_room_user_due", ["roomId", "userId", "sendAt"])
    // The overdue repair sweep. `pending` MUST lead, for the reason spelled out
    // on `by_viewOnce_live_deadline` above. Scanned as
    // `q.eq("pending", true).lt("sendAt", now)`, which stops at the first row
    // that is not yet due — so an idle deployment pays one index probe.
    .index("by_pending_due", ["pending", "sendAt"])
    // Account teardown, and the room teardown's per-sender pass.
    .index("by_user", ["userId"])
    // Room teardown: everything staged for a room that no longer exists.
    .index("by_room", ["roomId"])
    // Retention sweep (retention.ts): failed rows past 30 days. Optional
    // field, so the sweep bounds both ends.
    .index("by_failed_at", ["failedAt"]),

  // Who has opened which view-once message. A side table rather than a
  // `readBy` array on `messages`, for the reason the roomMembers comment gives:
  // O(messages × members) fan-out is what this schema deliberately avoids. It
  // also means a client's read set can be scoped to its OWN rows, so one person
  // opening a photo doesn't refire every other member's message subscription.
  //
  // A row is created at GRANT time, not when the viewer closes the picture. A
  // client that crashes mid-view has still spent its view — that is the whole
  // point, and it's what stops a hostile client from fetching bytes for free.
  viewOnceViews: defineTable({
    messageId: v.id("messages"),
    roomId: v.id("rooms"),
    userId: v.id("users"),
    viewedAt: v.number(),
    // Whether this view counts toward the burn. False for someone who joined
    // the room after the message was sent: they may open it, but they can't
    // release the blob on the real recipients' behalf.
    countsToward: v.boolean(),
    // Server-minted, single-purpose download ticket. The bytes are streamed by
    // the `/viewOnce` HTTP action against this, so the storage URL itself never
    // reaches a client. Reusable until `grantExpiresAt` — that window is the
    // retry path for a download that dies on bad cellular, and it opens no
    // cross-device hole because the nonce is ours, not the client's.
    grantNonce: v.optional(v.string()),
    grantExpiresAt: v.optional(v.number()),
  })
    .index("by_message", ["messageId"])
    .index("by_message_user", ["messageId", "userId"])
    .index("by_room_user", ["roomId", "userId"])
    // Account teardown: rows where the departing user was the VIEWER.
    .index("by_user", ["userId"]),

  // Vanish mode bookkeeping: ONE row per room that has vanish activity, never
  // for a normal room. Side table (not fields on `rooms`) because a burn must
  // not patch the room row, which fans out to every member's chat list. Only
  // screens open on the room subscribe to it. See vanish.ts.
  //
  // "Seen" cursors are `roomMembers.vanishSeenAt ?? joinedAt`. The two lowest
  // are cached here so a read by anyone else costs one read (this row) and no
  // member scan: only the lowest/second-lowest reader forces a rescan.
  vanishState: defineTable({
    roomId: v.id("rooms"),
    // Vanish is currently on (always true for a seen-clock secret room). The
    // row outlives it until the last promised message is gone.
    active: v.boolean(),
    // Seconds of grace after "seen by everyone". Copied here so a read never
    // touches the rooms row.
    afterSeen: v.number(),
    // Lowest cursor among members (everything at or below was seen by all),
    // who holds it, and the second-lowest (the bound for that person's OWN
    // messages, which never wait for them). `floor` is monotonic.
    floor: v.number(),
    slowestUserId: v.optional(v.id("users")),
    floor2: v.optional(v.number()),
    secondUserId: v.optional(v.id("users")),
    // The one pending burn: delete messages with createdAt <= burnUpTo, plus
    // burnWho's own messages with createdAt <= burnUpTo2, at burnAt.
    burnUpTo: v.optional(v.number()),
    burnWho: v.optional(v.id("users")),
    burnUpTo2: v.optional(v.number()),
    burnAt: v.optional(v.number()),
    burnJobId: v.optional(v.id("_scheduled_functions")),
    // The target recorded while a burn was pending, and when it was reached.
    // Rescheduled for nextReachedAt + afterSeen when the running burn ends.
    nextUpTo: v.optional(v.number()),
    nextWho: v.optional(v.id("users")),
    nextUpTo2: v.optional(v.number()),
    nextReachedAt: v.optional(v.number()),
    // How far (a createdAt) the burn's own-messages range has been scanned, so
    // skipped messages by other senders are not rescanned on every burn.
    sideDone: v.optional(v.number()),
    sideWho: v.optional(v.id("users")),
    // The single 24h-deadline job for the room and the instant it fires. The
    // job carries `at` as a token: a mismatch means it was superseded.
    deadlineJobId: v.optional(v.id("_scheduled_functions")),
    deadlineAt: v.optional(v.number()),
  })
    .index("by_room", ["roomId"])
    // The daily backstop: rooms whose deadline job is overdue (lost). Unset
    // sorts lowest, so the range is bounded below with gt(…, 0).
    .index("by_deadline", ["deadlineAt"]),

  // One row per (person named, message that named them) they have not SEEN
  // yet: the room's `@` badge and its jump-to-mention stack. See mentions.ts.
  //
  // A side table rather than a derivation from `roomMembers.lastReadAt`, which
  // is what `badges.unreadForRoom` does for the chat list: opening a room moves
  // that cursor to the newest message at once, so a mention three screens up
  // would be "read" before the reader ever scrolled to it. This table is
  // cleared by sight (`mentions.markSeen`), message by message, and works the
  // same across devices.
  //
  // Written by `sendCore` (explicit mentions inline, `@everyone` by a paged
  // fan-out) and by `editMessage` for mentions an edit adds. Never patched,
  // so nothing here invalidates any subscription but the named reader's own.
  mentionInbox: defineTable({
    userId: v.id("users"),
    roomId: v.id("rooms"),
    messageId: v.id("messages"),
    // The message's own `createdAt`, so the stack orders oldest-first.
    createdAt: v.number(),
  })
    // The reader's stack for one room, oldest first. Also account teardown.
    .index("by_user_room", ["userId", "roomId", "createdAt"])
    // Retention sweep (retention.gcMentionInbox).
    .index("by_created", ["createdAt"])
    // Seen / message teardown / idempotent insert.
    .index("by_message_user", ["messageId", "userId"])
    // Room teardown and leaving a room.
    .index("by_room_user", ["roomId", "userId"]),

  reactions: defineTable({
    messageId: v.id("messages"),
    userId: v.id("users"),
    emoji: v.string(),
    createdAt: v.number(),
    // A reaction to the whole album `messageId` heads, rather than to that
    // one photo. Kept on the first message so it needs no table of its own;
    // the flag keeps the two apart for uniqueness, the per-person cap and
    // display. Older clients see it as a reaction on the first photo.
    album: v.optional(v.boolean()),
  })
    .index("by_message", ["messageId"])
    .index("by_message_user", ["messageId", "userId"])
    // Account teardown walks every reaction a user ever left, including those
    // on messages that survive them.
    .index("by_user", ["userId"]),

  // ── Sticker packs ─────────────────────────────────────────────────────────
  //
  // Two kinds. "official" packs are seeded by `expressions:seedOfficialPacks`
  // and everybody sees them. A "personal" pack belongs to one user and holds
  // the stickers they made from their own photos; there is at most one per
  // user, created on their first sticker.
  //
  // KLIPY's stickers are NOT in here. They come from its API at browse time
  // and are never stored — see `messages.mediaSource`.
  stickerPacks: defineTable({
    // Stable name for idempotent seeding ("noto-moods"). Personal packs use
    // "personal:<userId>".
    slug: v.string(),
    title: v.string(),
    kind: v.string(), // "official" | "personal"
    ownerId: v.optional(v.id("users")),
    // Credit and licence for the art, shown in the pack's info sheet. The
    // Noto packs are CC BY 4.0, which requires exactly this.
    author: v.optional(v.string()),
    license: v.optional(v.string()),
    sourceUrl: v.optional(v.string()),
    // Where it sorts in the picker's pack strip.
    order: v.number(),
    createdAt: v.number(),
    // Official packs: live sticker count and the first live sticker's art,
    // kept by `insertOfficialSticker`/`retireOfficialStickers` so
    // `expressions:packList` is one document per pack. Unset on rows seeded
    // before these existed; packList then derives them (slower, still right).
    stickerCount: v.optional(v.number()),
    coverStorageId: v.optional(v.id("_storage")),
    coverFormat: v.optional(v.string()),
    // The deduplicated emoji of the live stickers as one string (variation
    // selectors stripped), so the store can search packs without loading them.
    // Kept by `refreshPackSummary`; unset until the operator backfill runs.
    emojis: v.optional(v.string()),
  })
    .index("by_slug", ["slug"])
    .index("by_kind_order", ["kind", "order"])
    .index("by_owner", ["ownerId"]),

  stickers: defineTable({
    packId: v.id("stickerPacks"),
    storageId: v.id("_storage"),
    // "lottie" (a Lottie JSON animation) or "image" (PNG, WebP or GIF, still
    // or animated).
    format: v.string(),
    // The emoji this sticker stands for, which is its alt text, its preview
    // on the chat list, the `content` of the message that carries it, and
    // what typing that emoji suggests it by.
    emoji: v.string(),
    width: v.number(),
    height: v.number(),
    order: v.number(),
    createdAt: v.number(),
    // Set when an owner deletes a personal sticker. The row and its blob stay,
    // because messages already sent point at them (`messages.stickerId`) and
    // must keep rendering; it just stops being listed.
    deletedAt: v.optional(v.number()),
  })
    .index("by_pack_order", ["packId", "order"]),

  // A user's recently sent and starred GIFs and stickers, one row per user,
  // so they follow the account across devices.
  //
  // Each entry is a small self-contained snapshot — enough to draw the tile
  // and send it again without another lookup. A KLIPY entry holds KLIPY's URLs
  // (never its files), exactly as a sent message does.
  userExpressions: defineTable({
    userId: v.id("users"),
    recents: v.array(expressionRef),
    favorites: v.array(expressionRef),
    // The official packs this user has added to their strip, in their order.
    // Absent means "never chosen" and reads as the default set
    // (`DEFAULT_PACK_SLUGS` in expressions.ts), so every account from before
    // the pack store — and every new one — starts somewhere sensible without
    // a backfill. Their personal pack is always shown and never listed here.
    installedPackIds: v.optional(v.array(v.id("stickerPacks"))),
    updatedAt: v.number(),
  })
    .index("by_user", ["userId"]),

  // Messages pinned to the top of a room. Many per room; any member may pin.
  //
  // A side table for the same reason `viewOnceViews` is one, and the reason is
  // sharper here: a `pinned` field on `messages` would patch a document that
  // `messages:list` reads, and that subscription refires on every doc it
  // touches (see the comment in messages.ts:list). One person pinning would
  // rebuild the entire transcript for every member of the room and reset each
  // reader's live window. Pins ride their own small subscription instead and
  // touch nothing the transcript reads.
  //
  // `roomId` is denormalized, like `viewOnceViews`: the only query that matters
  // is "this room's pins", and deriving the room from each message would mean a
  // scan. It is written server-side from `msg.roomId` and never taken from the
  // client, so a pin naming a room its message doesn't live in is not
  // representable.
  //
  // Every field is required, so no `undefined` ever reaches an index and the
  // ordering trap the `viewOnceLive` comment describes cannot apply. Each index
  // leads with an equality field.
  pinnedMessages: defineTable({
    roomId: v.id("rooms"),
    messageId: v.id("messages"),
    // Who pinned it. Named `userId` rather than `pinnedBy` so auth.ts's
    // `byUser` index helper applies verbatim, matching `reactions`.
    userId: v.id("users"),
    pinnedAt: v.number(),
  })
    // Serves both the live room query (prefix on roomId alone) and the
    // idempotence probe / unpin lookup (both fields). Convex indexes are
    // prefix-scannable, so one index covers both.
    .index("by_room_message", ["roomId", "messageId"])
    // Message teardown: `removeMessageAndFanout` holds a messageId and no room
    // scope. Without this there is no way to find a dying message's pin.
    .index("by_message", ["messageId"])
    // Account teardown, for pins this user left on messages that outlive them.
    // Same role as `reactions.by_user`.
    .index("by_user", ["userId"]),

  // One reader keeping one message, inside one room. The "SAVE" row in the
  // bubble menu and the "Saved messages" section of room info.
  //
  // ── Not the Saved Messages ROOM ────────────────────────────────────────────
  //
  // The product already has something called Saved Messages: the single-member
  // `dm:self:<userId>` notes-to-self room (`rooms.ensureSavedMessagesRoom`,
  // `ChatRoom.isSavedMessages` client-side). That is a PLACE you forward a COPY
  // to. This is a MARK on a message where it already lives, and copies nothing.
  //
  // The table is called `messageBookmarks` and not `savedMessages` precisely so
  // the two cannot be confused in code — `savedMessages` would read as "rows of
  // the saved-messages room" to everyone who touched it. The user-facing words
  // stay "Save" and "Saved messages"; only the code disambiguates.
  //
  // The distinction is the whole point of the feature. Forwarding into the
  // self-room duplicates content and strands it away from the conversation that
  // gave it meaning; a bookmark leaves it where it was said, and is how you get
  // back to it. It is also per-reader, so it says nothing to anyone else in the
  // room — unlike a pin, which is room state everybody sees.
  //
  // ── Why a table ────────────────────────────────────────────────────────────
  //
  // Everything the `pinnedMessages` comment above says applies, and one thing
  // more. A `savedBy` array on `messages` would be the O(messages × members)
  // fan-out the `roomMembers` comment rules out, AND every save would patch a
  // document `messages:list` reads — so one person quietly keeping something
  // for themselves would rebuild the transcript for every member of the room.
  // A cursor on the membership row (the `lastReadAt` trick) cannot help either:
  // a bookmark set is sparse and arbitrary, not a monotone watermark.
  //
  // `roomId` is denormalized exactly as `pinnedMessages` and `viewOnceViews`
  // denormalize it. Written server-side from `msg.roomId` and never taken from
  // the client, so a bookmark naming a room its message doesn't live in is not
  // representable. Every field is required, so no `undefined` reaches an index.
  messageBookmarks: defineTable({
    roomId: v.id("rooms"),
    messageId: v.id("messages"),
    // Whose bookmark. Named `userId` rather than `savedBy` so auth.ts's
    // `byUser` index helper applies verbatim, matching `pinnedMessages`.
    userId: v.id("users"),
    savedAt: v.number(),
  })
    // Four reads off one index, because Convex indexes are prefix-scannable:
    // this reader's bookmarks in this room (`roomId`+`userId`, the live query),
    // the idempotence probe and the unsave lookup (all three fields), the sweep
    // when this reader leaves the room (`roomId`+`userId` again), and
    // `wipeRoomCompletely`'s by-room sweep (`roomId` alone) — which is the same
    // one-index-range-instead-of-a-probe-per-message win that comment claims
    // for pins. `userId` sits ahead of `messageId` because no read ever asks
    // for a room's bookmarks across all readers.
    .index("by_room_user_message", ["roomId", "userId", "messageId"])
    // Message teardown: `removeMessageAndFanout` holds a messageId and no room
    // scope. Without this there is no way to find a dying message's bookmarks.
    .index("by_message", ["messageId"])
    // Account teardown. Not subsumed by `by_room_user_message` the way
    // `gameResults` subsumes its own — that index leads with `roomId`, so it
    // cannot answer "everything this user saved" without a full scan.
    .index("by_user", ["userId"]),

  // ── Interactive messages: polls, checklists and events ──────────────────────
  //
  // A message the room ANSWERS rather than reads. Three kinds today — a poll,
  // a checklist and an event with RSVPs — and they share this one table
  // because they are the same object with different words on it: a prompt, a
  // fixed set of choices, and a tally of who picked what.
  //
  // ── Why the definition is not on `messages` ────────────────────────────────
  //
  // It would fit: `latitude`/`longitude` live there, and a poll's question and
  // options are just as immutable as a pin's coordinates. But two of the three
  // kinds mutate their own definition after they are sent — a checklist grows
  // items, a poll gets closed — and `messages:list` is a live subscription that
  // hands every row it reads to every member of the room. Patching a message
  // document rebuilds the entire transcript on every device, which is the exact
  // cost the `pinnedMessages` comment above refuses for the same reason. One
  // person ticking "buy milk" would re-deliver a thousand messages to everyone.
  //
  // So the message row carries only `type` and `content` — and `content` is the
  // question, the checklist title or the event name, deliberately. That single
  // choice is what makes every existing denormalized copy of `content` correct
  // for free: the room card preview, the push body, `replyToPreview`, search and
  // the clipboard all already know what to do with a sentence. Nothing had to
  // learn about polls to render one in a chat list.
  //
  // ── Why the tallies are on this row and not counted on read ────────────────
  //
  // Counting responses inside the read query would make the tally exact by
  // construction, and it is what `messages:list` does for reactions. The
  // difference is fan-out: that query re-reads one small index range per
  // message, whereas a room-scoped read of interaction state would re-read
  // EVERY response of EVERY poll in the room on every single vote, on the box
  // `crons.ts:6-13` describes. Denormalizing moves that work to the writer,
  // where it happens once.
  //
  // The counters cannot drift, and it is not care that stops them: `respond`
  // does not increment anything. It writes the response row and then RECOUNTS
  // this row from the full response set, in the same transaction — so the
  // stored tally is a pure function of the rows it summarises, exactly like
  // `galleryBucket` is a pure function of the message it describes.
  messageInteractions: defineTable({
    // Whispers: copied from the message when it is one, so the room-wide
    // interaction readers can gate on the row in hand (no extra message read).
    whisperTo: v.optional(v.array(v.id("users"))),
    // The message this is the body of. One row per message, always — a
    // `poll`-typed message with no row here renders as a bare prompt with no
    // choices, which is why `interactions:create` writes both in one
    // transaction and `removeMessageAndFanout` deletes both.
    messageId: v.id("messages"),
    // Denormalized exactly as `pinnedMessages` and `messageBookmarks`
    // denormalize it, and for the same two reasons: the live read is
    // "this room's interactions", and deriving the room from each message
    // would be a get per row. Written server-side from `msg.roomId`, never
    // taken from the client.
    roomId: v.id("rooms"),
    // "poll" | "checklist" | "event", mirroring `messages.type` on the row this
    // belongs to. Stored rather than read back off the message because every
    // query here ranges over THIS table and would otherwise need a `get` per
    // row to find out what it was looking at.
    kind: v.string(),
    // Who posed it — and ALWAYS the same person as `messages.userId` on the row
    // this belongs to. That is an invariant, not a coincidence, and it is
    // load-bearing: this row is only ever written in the same transaction as
    // its message and by the same caller (`interactions:create`, and
    // `forkInteraction` for a forward, which makes the forwarder the author of
    // their copy). It is what lets account teardown reach every interaction a
    // departing user authored through the message sweep it already does, so
    // this table needs no `by_creator` index — see `auth.ts`.
    //
    // A future path that wrote an interaction on somebody else's message would
    // break that sweep silently. There is deliberately no such path.
    createdBy: v.id("users"),
    createdAt: v.number(),

    // ── The choices, and their tally ─────────────────────────────────────────
    //
    // A poll's options, a checklist's items, or the three RSVP buttons. One
    // array for all three kinds because the read side is identical: walk it,
    // draw a row per entry, show `count` against it.
    //
    // [id] is a stable token, NOT an array index, and that is load-bearing for
    // exactly one kind: a checklist grows items after it is sent, and if ticks
    // were keyed by position then adding an item above a ticked one would move
    // the tick to a different task. Poll options and RSVP statuses cannot move,
    // so for them the distinction costs nothing and buys uniformity.
    //
    // [count] and [respondents] are the recounted tally described above.
    // `count` is the full number; `respondents` is the first
    // `RESPONDENT_PREVIEW_CAP` of them, in the order they answered, so a card
    // can show faces without a second query. The rest come from
    // `interactions:respondents` when somebody taps through — the same
    // count-inline / names-on-demand split `reactions` and its details sheet
    // already use.
    //
    // [respondents] is ABSENT, not empty, on an anonymous poll. Not written
    // rather than stripped on read, for the reason `posterStorageId` is not
    // written on an armed send: a read-path filter is a list somebody has to
    // remember to keep current, and the promise here ("nobody sees who voted")
    // is the entire feature. A name that never reaches this row cannot leak
    // from it. `interactionResponses` still records the voter — one vote per
    // person has to be enforceable, and a vote has to be retractable — but
    // nothing reads those rows out to a client for an anonymous poll.
    choices: v.array(
      v.object({
        id: v.string(),
        label: v.string(),
        count: v.number(),
        respondents: v.optional(
          v.array(
            v.object({
              userId: v.id("users"),
              // Names resolve from `profiles` by `userId`.
              at: v.number(),
            })
          )
        ),
      })
    ),

    // How many distinct people have answered at all. Not derivable from the
    // per-choice counts once `multiple` is on, where one voter contributes to
    // several — and "12 voted" is what a poll footer says, not "19 votes".
    respondentCount: v.number(),

    // ── Poll ─────────────────────────────────────────────────────────────────
    //
    // All four absent on the other two kinds. Sparse rather than defaulted for
    // the reason the whole schema is: an absent field affords nothing to a
    // client that predates it.
    //
    // [multiple] lets one voter pick several options. [anonymous] is the
    // toggle described above, and is OFF by default — a poll in a group chat
    // is a conversation, and who said what is the interesting half of it.
    multiple: v.optional(v.boolean()),
    anonymous: v.optional(v.boolean()),
    // Quiz mode: exactly one option is right, and getting it wrong is the
    // point. Implies single-answer and no retraction — see `interactions.respond`.
    quiz: v.optional(v.boolean()),
    // Which choice is the correct one, and the optional note explaining it.
    //
    // WITHHELD on read from anyone who has not answered yet — see
    // `sanitizeInteraction`. Unlike `respondents` above this one cannot simply
    // be left unwritten, because the server has to know the answer to mark
    // anybody right; so this is the one field here that a read-path filter
    // genuinely guards, and the filter is written as a whitelist of what a
    // pre-answer viewer gets rather than a blacklist of what they don't.
    correctChoiceId: v.optional(v.string()),
    explanation: v.optional(v.string()),

    // ── Checklist ────────────────────────────────────────────────────────────
    //
    // Who, other than the author, may act on it. Both default ON — a checklist
    // one person can tick is a note, not a shared list — and both are enforced
    // server-side in `respond` and `addItem`, not merely hidden client-side.
    othersMayCheck: v.optional(v.boolean()),
    othersMayAdd: v.optional(v.boolean()),
    // The next item id to hand out, as a monotone counter.
    //
    // NOT `choices.length`, and the difference is a correctness bug rather
    // than a style choice: removing an item and adding another would reuse the
    // dead item's id, and any tick still holding that id — a delete that raced
    // a tick, a client replaying a queued one — would reappear on the new
    // task. A counter that only ever goes up cannot be made to point at two
    // different things. Absent on lists written before it existed, which is
    // safe to fall back to the length for: nothing could remove an item from
    // one of those, so no id has ever been retired.
    nextItemId: v.optional(v.number()),

    // ── Event ────────────────────────────────────────────────────────────────
    //
    // Unix ms, and [startsAt] is the only required half — an event with no end
    // is the ordinary case ("dinner at 8"), and inventing a duration for it
    // would put a wrong fact on the card. [place] is free text, deliberately
    // NOT coordinates: an address someone typed is a thing they chose to say,
    // whereas a pin is a location share, and this table is not the place to
    // grow a second one of those with none of `messages`' safeguards.
    startsAt: v.optional(v.number()),
    endsAt: v.optional(v.number()),
    place: v.optional(v.string()),

    // ── Closing ──────────────────────────────────────────────────────────────
    //
    // Set when the author or a room admin ends it. A closed interaction takes
    // no further responses and reveals a quiz's answer to everybody. One-way:
    // there is no reopen, because "the results are final" is the only thing
    // closing communicates and a reopen would make it a lie.
    closedAt: v.optional(v.number()),
    closedBy: v.optional(v.id("users")),
  })
    // The one-row-per-message lookup: every mutation here starts by resolving
    // the message it was handed, and `removeMessageAndFanout` holds a messageId
    // and no room scope.
    .index("by_message", ["messageId"])
    // The room's live window, and `wipeRoomCompletely`'s by-room sweep as a
    // prefix scan on `roomId` alone. Time-ordered because `listForRoom` takes
    // the newest N — see the comment there on why the window matches
    // `messages:list`'s own.
    //
    // No `by_creator`, unlike `reactions.by_user` and `pinnedMessages.by_user`.
    // Those exist because a reaction or a pin can sit on somebody else's
    // message, so account teardown cannot reach them through the sender sweep.
    // An interaction never can — see the invariant on `createdBy` above — so
    // the index would be write cost for a query nothing needs to make.
    .index("by_room_time", ["roomId", "createdAt"]),

  // One person's answer to one choice: a vote, a tick, or an RSVP.
  //
  // The authoritative record; `messageInteractions.choices[].count` is only its
  // summary. Rows exist here even for an anonymous poll, because one-vote-per-
  // person has to be enforceable and a vote has to be retractable — neither is
  // possible against a counter. What anonymity changes is that nothing reads
  // these rows out to a client: the tally is written without names, and
  // `interactions:respondents` refuses the poll outright.
  //
  // A row per (message, user, choice) rather than one row per (message, user)
  // holding an array, because `multiple` polls let one person pick several and
  // an array would make "add one vote" a read-modify-write of somebody's whole
  // ballot. Single-answer kinds enforce their own cardinality by deleting the
  // old row in the same transaction as the new one.
  interactionResponses: defineTable({
    messageId: v.id("messages"),
    // Denormalized for the account- and room-teardown sweeps, exactly as the
    // table above denormalizes it.
    roomId: v.id("rooms"),
    userId: v.id("users"),
    // Which choice — `messageInteractions.choices[].id`, and a string for all
    // three kinds so one index serves them: a poll option's ordinal, a
    // checklist item's stable id, or one of the three RSVP tokens.
    choiceId: v.string(),
    // Names resolve from `profiles` by `userId` (no name copy on the row).
    createdAt: v.number(),
  })
    // Four reads off one index, because Convex indexes are prefix-scannable:
    // the recount (`messageId` alone, which is also the per-choice bucketing —
    // see below), this voter's existing ballot (`messageId`+`userId`), the
    // idempotence probe and the retract lookup (all three).
    //
    // There is deliberately NO `by_message_choice`. It looks like the right
    // index for "who picked option 2", but the recount in `respond` already
    // reads every response for the message in one prefix scan on this index —
    // so that read exists and is the real bound either way, and the
    // respondents sheet can bucket the same scan in JS. A second index would
    // add write amplification to the hottest table this feature has in
    // exchange for a scan the writer is already paying for.
    .index("by_message_user", ["messageId", "userId", "choiceId"])
    // "Everything I answered in this room", which is the per-viewer half of
    // the room's live state — and `wipeRoomCompletely`'s sweep as a prefix on
    // `roomId`. Scoping the live read to one reader's own rows is what keeps
    // one person voting out of every other member's read set; the tally
    // refires them, and nothing else does. Same trick as
    // `speakerColors.by_viewer_room_subject`.
    .index("by_room_user", ["roomId", "userId"])
    // Account teardown. Not subsumed by `by_room_user` — that leads with
    // `roomId`, so it cannot answer "everything this user answered".
    .index("by_user", ["userId"]),

  // One reader's manual colour choices for the people in a room.
  //
  // Per-speaker colours are normally DERIVED (see `SpeakerSlots` on the client):
  // a hash of the user id, de-collided in join order, needing no stored state at
  // all. This table exists only for the overrides — "make jun the teal one" —
  // and holds nothing for the overwhelming majority of readers and rooms.
  //
  // ITS OWN TABLE, deliberately, rather than a field on `roomMembers`. That row
  // looked like the natural home: it is already per-member, already per-room,
  // and already patched per-viewer by `markRoomRead`. But `rooms:getMembers`
  // reads EVERY membership row in the room, so a Convex subscription to it is
  // invalidated by a write to ANY of them — meaning one person picking a colour
  // would re-run the roster query, and re-deliver the whole roster, on every
  // other member's device. Here, `by_viewer_room_subject` scopes the live query
  // to one reader's own rows, so a write lands in nobody else's read set and
  // fans out to nobody.
  //
  // [slot] is an index into the palette, NOT a colour. Colours are conditioned
  // per theme (hue from the slot, saturation and lightness from the theme), so
  // a stored slot follows the reader across all thirteen themes and keeps
  // clearing its contrast floors in each. A stored ARGB would be a Cyberpunk
  // green pasted onto Risograph cream.
  speakerColors: defineTable({
    // WHOSE reading preference. Nobody else's client ever reads these rows —
    // an override is a fact about how one person wants to read a room, not
    // about the person it names, so there is no permission question and
    // nothing to reconcile between two members who disagree.
    viewerId: v.id("users"),
    roomId: v.id("rooms"),
    // Who the colour was pinned ON.
    subjectId: v.id("users"),
    // 0 .. kSpeakerSlotCount-1, validated in `speakerColors.setSlot`.
    slot: v.number(),
  })
    // Three reads off one index, the same prefix-scan trick `messageBookmarks`
    // documents: this reader's whole set (`viewerId` alone — the one live
    // subscription, held app-wide rather than per room), this reader's set in
    // one room, and the exact row for an upsert or a clear.
    .index("by_viewer_room_subject", ["viewerId", "roomId", "subjectId"])
    // Room teardown (`roomCleanup.wipeRoomContents`, every reader's rows), and
    // the half of a departure that the leaver's own sweep cannot see: the
    // overrides OTHER people set about them, which would otherwise pin a colour
    // on someone who is no longer in the room and quietly hold a palette slot
    // shut against whoever joins next.
    .index("by_room_subject", ["roomId", "subjectId"])
    // Account teardown. Not subsumed by the index above — that one leads with
    // `roomId`, so it cannot answer "every room where somebody pinned a colour
    // on this user" without a full scan.
    .index("by_subject", ["subjectId"]),

  // ── Feed board ─────────────────────────────────────────────────────────────
  //
  // ONE table for two features. A "highlight" (a photo worth showing, with an
  // optional caption) and a "point" (you saw a celebrity; you washed the car
  // and it rained) are the same object: media + words + who + when. The only
  // difference is whether it carries a `tag`.
  //
  // That collapse is load-bearing rather than tidy-minded. It means the
  // standings board in phase 4 needs no write path of its own — it is a
  // different READ of the rows the composer already writes — and it means
  // tagging a photo you just took is one tap rather than a second feature.
  moments: defineTable({
    userId: v.id("users"),
    // "YYYY-MM-DD" in the AUTHOR's local zone, computed client-side. Stored
    // rather than derived from createdAt because "which day was this" is a
    // question only the author's timezone can answer, and the server has no
    // idea what that is. Zero-padded so it sorts lexicographically, which is
    // what lets the indexes below range-scan it without a numeric twin.
    dayKey: v.string(),
    // Absent for a plain highlight. Set to a tag id ("fate" | "jinx" | "luck"
    // | "calledIt" | "npc") when the moment also scores.
    //
    // MUST stay UNSET rather than written as "none"/"" for untagged rows.
    // Convex has no sparse indexes and orders `undefined` before every string,
    // so a written sentinel would put every highlight inside the scanned
    // prefix of `by_user_tag` and turn a point-count into a full scan of that
    // user's history. `eq("tag", "jinx")` never enters an absent prefix.
    tag: v.optional(v.string()),
    caption: v.optional(v.string()),
    mediaStorageId: v.optional(v.id("_storage")),
    // Video poster frame. Android/iOS only — video_thumbnail has no web or
    // desktop implementation, so moments composed there keep the play glyph
    // permanently, exactly as `messages.posterStorageId` does.
    posterStorageId: v.optional(v.id("_storage")),
    mediaKind: v.optional(v.string()), // "image" | "video"
    // A link the highlight carries (a Reddit thread, an article), with the
    // preview its AUTHOR's device built once: no viewer fetches the page and
    // leaks their IP to it, the message `linkPreview` rule. The preview's
    // picture is `posterStorageId` on a photo or words-only row; a video's
    // poster is its frame, so a video's link card has no picture. Strings are
    // capped by `LINK_PREVIEW_CAPS` (messages.ts) in `feed.post`.
    link: v.optional(
      v.object({
        url: v.string(),
        title: v.optional(v.string()),
        description: v.optional(v.string()),
        siteName: v.optional(v.string()),
      })
    ),
    createdAt: v.number(),
    // When this drops off friends' boards. The row and the blob both survive:
    // the author keeps it in their archive forever. So this is a LISTING rule,
    // not a deletion deadline, and deliberately not a `ctx.scheduler.runAt`.
    expiresAt: v.number(),

    // The author's name, handle and face resolve from `profiles` by `userId`
    // (the denormalized author copies are gone).

    // How many rows `momentComments` holds for this moment, replies included.
    // A counter rather than a count: the board renders a comment pill on every
    // card, and counting would mean one more indexed `.collect()` per moment
    // inside a subscribed query whose cost already scales with friends ×
    // moments. Written in the same transaction as the comment it counts, so it
    // cannot drift. Optional — every moment from before comments existed has
    // none, which reads as 0.
    commentCount: v.optional(v.number()),
  })
    // The author's own archive, newest first. Also the per-friend read the
    // board fans out over.
    .index("by_user_created", ["userId", "createdAt"])
    // "everything this friend posted today" — the board's hot path.
    .index("by_user_day", ["userId", "dayKey"])
    // Per-type point counts for one person. `tag` sits behind `userId`, so an
    // equality match is an exact three-part prefix and the absent-value
    // ordering above never costs a scan.
    .index("by_user_tag_day", ["userId", "tag", "dayKey"])
    // Account teardown (auth.ts purgeUser).
    .index("by_user", ["userId"])
    // Blob release: whether any other moment still points at these bytes.
    .index("by_media", ["mediaStorageId"])
    .index("by_poster", ["posterStorageId"]),

  // Who has already seen which moment — drives the unseen ring on the rail.
  //
  // Its own table rather than a `seenBy` array on the moment: an array would
  // make every viewer's first look a WRITE to the moment row, which the
  // subscribed board reads, so opening the rail would re-fire the board for
  // every friend. Same reasoning as `pinnedMessages` and `viewOnceViews`.
  momentViews: defineTable({
    momentId: v.id("moments"),
    viewerId: v.id("users"),
    viewedAt: v.number(),
  })
    .index("by_moment_viewer", ["momentId", "viewerId"])
    .index("by_moment", ["momentId"])
    // Account teardown.
    .index("by_viewer", ["viewerId"])
    // Retention sweep (retention.ts): views of long-expired moments.
    .index("by_viewed_at", ["viewedAt"]),

  // Reactions on a moment. Mirrors `reactions` on messages exactly, including
  // the one-row-per-(moment,user,emoji) idempotency.
  momentReactions: defineTable({
    momentId: v.id("moments"),
    userId: v.id("users"),
    emoji: v.string(),
    createdAt: v.number(),
    // The reactor's name, handle and face resolve from `profiles` by `userId`.
  })
    .index("by_moment", ["momentId"])
    .index("by_moment_user", ["momentId", "userId"])
    // Account teardown.
    .index("by_user", ["userId"]),

  // A comment on a highlight, or a reply to one.
  //
  // Instagram's shape: ONE level of threading. A reply always hangs off a
  // top-level comment (`parentId` is that root, never another reply), and
  // replying to a reply keeps it in the same thread with `replyToName` saying
  // who it answers. Deeper trees read as a maze on a phone, and every
  // big-platform comment surface has converged on exactly this.
  //
  // Words, a sticker, or a GIF — never a photo. A photo comment would be a
  // second highlight posted onto somebody else's, outside their control; a
  // sticker or a GIF is a reaction with more to say. So there is no storage-id
  // column for the commenter to fill: the sticker blob is resolved from the
  // `stickers` row server-side (see `messages.expressionFieldsFor`), and a GIF
  // is a KLIPY URL that passed `isKlipyUrl`.
  momentComments: defineTable({
    momentId: v.id("moments"),
    userId: v.id("users"),
    // The thread root this replies to. Absent on a top-level comment.
    parentId: v.optional(v.id("momentComments")),
    // Who a reply answers, when it answers a reply rather than the root —
    // rendered as a leading "@name" (resolved from `profiles`).
    replyToUserId: v.optional(v.id("users")),
    text: v.optional(v.string()),
    // "gif" | "sticker" when the comment carries one. Absent for words alone.
    expressionKind: v.optional(v.string()),
    mediaSource: v.optional(v.string()), // "klipy" | "pack" | "personal"
    mediaUrl: v.optional(v.string()),
    mediaPreviewUrl: v.optional(v.string()),
    mediaRef: v.optional(v.string()),
    mediaWidth: v.optional(v.number()),
    mediaHeight: v.optional(v.number()),
    stickerId: v.optional(v.id("stickers")),
    stickerStorageId: v.optional(v.id("_storage")),
    stickerFormat: v.optional(v.string()),
    // The sticker's emoji, as alt text.
    alt: v.optional(v.string()),
    createdAt: v.number(),
  })
    // A moment's whole conversation, oldest first.
    .index("by_moment_created", ["momentId", "createdAt"])
    // A thread's replies, for cascading a root's delete.
    .index("by_parent", ["parentId"])
    // Account teardown.
    .index("by_user", ["userId"]),

  // Reactions on a comment. `momentReactions` again, one level down — and
  // carrying `momentId` so the comments query can read every reaction on a
  // moment's conversation in ONE indexed range instead of one per comment.
  momentCommentReactions: defineTable({
    commentId: v.id("momentComments"),
    momentId: v.id("moments"),
    userId: v.id("users"),
    emoji: v.string(),
    createdAt: v.number(),
  })
    .index("by_moment", ["momentId"])
    .index("by_comment", ["commentId"])
    .index("by_comment_user", ["commentId", "userId"])
    // Account teardown.
    .index("by_user", ["userId"]),

  // One row per player per day of the daily puzzle.
  //
  // There is no companion `puzzleDays` table: the answer is derived from the
  // day key by a pure function (`puzzle.answerFor`), so there is nothing to
  // create, nothing to seed, and no race between the day's first two players.
  // One row per user: rewarded-ad lifelines ("bananas"). Bounded by users
  // (purged with the account). Written only by the owner's own spends and by
  // AdMob's server-side verification callback, read only by the owner's
  // wallet subscription. Design: docs/design/rewarded-ads.md.
  lifelines: defineTable({
    userId: v.id("users"),
    balance: v.number(),
    // UTC day of the last rewarded ad, and how many on that day (cap + bonus).
    adDay: v.optional(v.string()),
    adsToday: v.optional(v.number()),
    // UTC day the free daily banana was last claimed.
    freeDay: v.optional(v.string()),
    // Last few AdMob transaction ids, newest last (<= 20), so a retried
    // callback never credits twice.
    recentTx: v.optional(v.array(v.string())),
    totalAds: v.optional(v.number()),
    updatedAt: v.number(),
    // Bananas & unlocks (docs/design/bananas-and-unlocks.html): SINGLE catalog
    // ids this user owns (<= 60; bundles store their members), and the
    // one-time flags.
    owned: v.optional(v.array(v.string())),
    firstPickUsed: v.optional(v.boolean()),
    firstPackUsed: v.optional(v.boolean()),
    launchGiftAt: v.optional(v.number()),
    // Child rules, set by a guardian (`family:setBananaRules`). Absent: the
    // child may ask, spends on everything, no allowance, no auto-yes.
    askOff: v.optional(v.boolean()),
    spend: v.optional(v.string()), // "all" | "lifelines" | "none"
    allowancePerWeek: v.optional(v.number()),
    allowanceFrom: v.optional(v.id("users")),
    allowanceWeek: v.optional(v.number()), // weekOrdinal last paid
    autoYesPerWeek: v.optional(v.number()),
    autoYesFrom: v.optional(v.id("users")),
    autoYesWeek: v.optional(v.number()),
    autoYesSpent: v.optional(v.number()),
  }).index("by_user", ["userId"]),

  // Append-only banana ledger: one row per purchase, unlock, gift, allowance
  // or refund (signed `amount`). Support and refunds read it; nothing
  // subscribes to it. Kept for the life of the account (financial record,
  // cascades with it). `by_storeTx` dedupes store webhooks.
  bananaLedger: defineTable({
    userId: v.id("users"),
    kind: v.string(),
    amount: v.number(),
    item: v.optional(v.string()),
    storeTx: v.optional(v.string()),
    otherUserId: v.optional(v.id("users")),
    at: v.number(),
  })
    .index("by_user", ["userId", "at"])
    .index("by_storeTx", ["storeTx"]),

  // A child asking a guardian to unlock something. At most 3 open per child;
  // open rows expire after 7 days (checked on read, no cron). Cascades with
  // the child; decided rows are kept as history of what the guardian paid for.
  bananaRequests: defineTable({
    childId: v.id("users"),
    item: v.string(),
    price: v.number(),
    note: v.optional(v.string()),
    sticker: v.optional(v.string()),
    // "open" | "approved" | "declined" | "gifted" | "withdrawn" | "done"
    status: v.string(),
    decidedBy: v.optional(v.id("users")),
    createdAt: v.number(),
    decidedAt: v.optional(v.number()),
  })
    .index("by_child_status", ["childId", "status"])
    .index("by_child_item", ["childId", "item"]),

  puzzleResults: defineTable({
    userId: v.id("users"),
    dayKey: v.string(),
    // Every guess so far, oldest first, each an array of SLOTS symbol indices.
    // Feedback is NOT stored — it is a pure function of (guess, answer) and
    // storing it would be a second source of truth that can disagree.
    guesses: v.array(v.array(v.number())),
    solved: v.boolean(),
    createdAt: v.number(),
    updatedAt: v.number(),
    // Set once the player can no longer act: solved, out of guesses with no
    // extra guess left to buy, or `conceded`.
    finishedAt: v.optional(v.number()),
    // Guesses bought past MAX_GUESSES with a lifeline (0..MAX_EXTRA_GUESSES).
    // Out of guesses with some still buyable, the row stays open and the
    // answer hidden until the player buys one or concedes.
    extraGuesses: v.optional(v.number()),
    // The player asked for the answer instead of buying another guess.
    conceded: v.optional(v.boolean()),
    // When the player told their friends about this result — the same gate,
    // for the same reason, as `gameResults.sharedAt` below: a fan-out to every
    // friend must be refused by the server the second time, not by a client a
    // reinstall away from forgetting it pressed the button.
    sharedAt: v.optional(v.number()),
  })
    .index("by_user_day", ["userId", "dayKey"])
    // A friend's FINISHED result for the day, for `feed.board`. Read with
    // `.gt("finishedAt", 0)`: an unset `finishedAt` sorts below every number,
    // so in-progress rows sit outside the read range and a friend's guesses
    // do not re-run every board subscribed to them, only their finish does.
    .index("by_user_day_finished", ["userId", "dayKey", "finishedAt"])
    // Account teardown (auth.ts purgeUser).
    .index("by_user", ["userId"])
    // Retention fold (retention.ts): oldest days first, across users.
    .index("by_day", ["dayKey"]),

  // One row per player per day per daily GAME — Queens, Tango, Zip, Mini
  // Sudoku. Same model as `puzzleResults` above and for the same reasons: the
  // board is a pure function of the day key (`convex/games/*.ts`), so there is
  // nothing to seed and no race between the day's first two players.
  //
  // Deliberately NOT folded into `puzzleResults`. That table stores a list of
  // guesses and is ranked by how many were needed; these are ranked by elapsed
  // time and store a finished grid. Sharing a row would mean half the columns
  // being optional and every reader re-deriving which game it is holding.
  //
  // One index, three uses: its prefixes serve [userId] for account teardown,
  // [userId, dayKey] for "everything I played today" (the whole hub in one
  // read), and the full triple for a single game's row.
  gameResults: defineTable({
    userId: v.id("users"),
    dayKey: v.string(),
    // "queens" | "tango" | "zip" | "sudoku". A string rather than a union so
    // adding next month's game is a deploy of one file, not a schema migration
    // over live rows — `games.ts` owns the list that is actually accepted.
    game: v.string(),
    // Server clock at the player's first move. The ceiling on a reported time:
    // see `submit` in games.ts for why the duration itself is client-reported.
    startedAt: v.number(),
    // How long the player says the board was actually in front of them. Absent
    // until they finish. Solved rows are ranked by this.
    durationMs: v.optional(v.number()),
    solved: v.boolean(),
    // Asked for the answer. Kept apart from `solved: false` because an
    // unfinished board is private and a surrender is a result — the standings
    // show it, the way an unsolved daily puzzle shows as X/6.
    gaveUp: v.boolean(),
    finishedAt: v.optional(v.number()),
    // Advisory, shown next to a result and never used for ranking. Sorting on
    // a number the client reports and the server cannot check would make the
    // leaderboard a claim rather than a race.
    hintsUsed: v.number(),
    // Hints bought past FREE_HINTS with a lifeline (0..MAX_BOUGHT_HINTS).
    hintsBought: v.optional(v.number()),
    mistakes: v.number(),
    // The board as they left it, so closing the app mid-game does not throw
    // the work away. Written on leaving the screen, not per move.
    progress: v.optional(v.array(v.number())),
    // The stopwatch, saved alongside `progress`. Without it a player who backs
    // out at four minutes and returns is handed a clock reading zero, which is
    // a better time than anyone who sat still and finished it.
    elapsedMs: v.optional(v.number()),
    // When the player pushed this result to their friends, via the "tell
    // friends" action on the result card. Absent until they do, and the whole
    // gate on doing it twice.
    //
    // Stored rather than tracked client-side because the client that would
    // remember is the one being defended against: the share is a fan-out to
    // every friend, and a button that survives a reinstall is a button that
    // notifies fifty people again. `games:shareResult` refuses a row that
    // already carries this.
    sharedAt: v.optional(v.number()),
  })
    .index("by_user_day_game", ["userId", "dayKey", "game"])
    // A friend's FINISHED games for the day, for `feed.board`, read with
    // `.gt("finishedAt", 0)` so an unset `finishedAt` (sorts lowest) is out of
    // range. Without it every start, hint and autosave a friend makes re-ran
    // the board of everyone subscribed to them, for rows the board then
    // skipped anyway.
    .index("by_user_day_finished", ["userId", "dayKey", "finishedAt"])
    // Retention fold (retention.ts): oldest days first, across users.
    .index("by_day", ["dayKey"]),

  // One row per player per game, ALL TIME: their best, and how many times they
  // have solved it. Kept by `records.noteSolve` from `games.submit` and
  // `puzzle.guess`, and filled for history once by `records.backfill`.
  //
  // Denormalized on purpose. "Every friend's best Queens" computed from
  // `gameResults` is a scan of each friend's entire history — a year of four
  // games a day is ~1,500 rows per person, times two hundred friends, on every
  // open of a screen. Here it is one indexed read per person.
  // Yearly rollup of daily results older than a year (retention.ts folds
  // `gameResults` and `puzzleResults` into this, then deletes the rows). One
  // row per player per game per calendar year of the result's `dayKey`; the code
  // puzzle uses game "code". It holds exactly what `records:backfill` needs to
  // rebuild `gameRecords` (best, solve count, streaks) without the day rows.
  // Every other reader looks at one named day and never sees a folded one.
  gameResultYears: defineTable({
    userId: v.id("users"),
    game: v.string(),
    year: v.string(), // "2025"
    // The `gameRecords` tally for this year: solves counted, the best CLEAN
    // score (lower wins) with the day and moment it was set. Before a clean
    // solve exists, `dayKey`/`achievedAt` name the first solve of the year.
    solves: v.number(),
    best: v.optional(v.number()),
    dayKey: v.string(),
    achievedAt: v.number(),
    // Streak state of this year alone, replayed with `extendStreak`: the run
    // ending on `lastSolvedDayKey`, the longest run, and the run that began on
    // `firstSolvedDayKey` (so a run crossing New Year joins its two halves).
    firstSolvedDayKey: v.string(),
    firstRun: v.number(),
    lastSolvedDayKey: v.string(),
    streak: v.number(),
    bestStreak: v.number(),
  }).index("by_user_game_year", ["userId", "game", "year"]),

  // "Beat my time": a daily result sent into a chat as a challenge. The card
  // is a `messages` row of type "challenge" whose `content` is a readable
  // line; this is its body — immutable once written, which is why the card
  // fetches it once rather than subscribing. Copied from the sender's own
  // finished `gameResults` row at send time, never from the client.
  gameChallenges: defineTable({
    messageId: v.id("messages"),
    roomId: v.id("rooms"),
    userId: v.id("users"),
    // Denormalized at send time, like `senderName`.
    name: v.string(),
    game: v.string(),
    dayKey: v.string(),
    durationMs: v.number(),
    hintsUsed: v.number(),
    createdAt: v.number(),
  })
    .index("by_message", ["messageId"])
    .index("by_room", ["roomId"])
    .index("by_user", ["userId"]),

  gameRecords: defineTable({
    userId: v.id("users"),
    // One of the four dailies' ids (`games.GAMES`), or "code" for the symbol
    // puzzle. A string for the reason `gameResults.game` is one.
    game: v.string(),
    // Lower wins in both units: milliseconds for the timed boards, guesses
    // for the code. Absent until the first CLEAN solve — one with no hint. A
    // hinted solve still counts toward `solves` and the streak (the player
    // did finish the board), but a time bought with revealed cells is not a
    // record, and the board would otherwise crown it without saying so.
    best: v.optional(v.number()),
    // The day the best was set, and when — `achievedAt` is also what a
    // reaction is FOR (see `recordReactions`), so a new best starts clean.
    // Until there is a best, the first solve's day and moment.
    dayKey: v.string(),
    achievedAt: v.number(),
    // Every solve of this game, best or not. Surrenders do not count.
    solves: v.number(),
    // Consecutive days solved, ending on `lastSolvedDayKey`, and the longest
    // run ever. Optional only for rows written before streaks existed;
    // `records.backfill` fills them. A surrender is not a solve, so a day
    // given up breaks the run exactly as a day skipped does.
    streak: v.optional(v.number()),
    bestStreak: v.optional(v.number()),
    lastSolvedDayKey: v.optional(v.string()),
  })
    // Its [userId] prefix is both "everything this person holds" (the board,
    // account teardown) and, with the game, the upsert on every solve.
    .index("by_user_game", ["userId", "game"]),

  // A friend's reaction to somebody's all-time best. One per friend per record;
  // choosing another emoji replaces it.
  recordReactions: defineTable({
    recordId: v.id("gameRecords"),
    // The `gameRecords.achievedAt` this was a reaction TO. When the record is
    // beaten the row is swept, and a straggler that survived would be filtered
    // by this — cheering a time that no longer stands would be cheering the
    // wrong thing.
    achievedAt: v.number(),
    userId: v.id("users"),
    emoji: v.string(),
    createdAt: v.number(),
  })
    // [recordId] prefix: everything on one record.
    .index("by_record_user", ["recordId", "userId"])
    // Account teardown of the reactor.
    .index("by_user", ["userId"]),

  // `pushReceipts` used to live here. It held a OneSignal notification id per
  // (user, message) so a delete-or-read could call DELETE /notifications/{id}
  // and cancel a push OneSignal had not yet handed to APNs/FCM. Talking to
  // Apple and Google directly means there is no such queue and no such API —
  // a push is accepted or it isn't. Its three jobs are now done by
  // apns-collapse-id / the Android notification tag / the Web Push Topic
  // header (a later push replaces the displayed one), by the sentAt-vs-
  // lastReadAt check in push.sendAlert (which skips the send rather than
  // racing to undo it), and by per-kind expiration.

  typingIndicators: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    updatedAt: v.number(),
    // When the row was last WRITTEN, which the refresh throttle keys on.
    // Separate from `updatedAt` because `clearTyping` zeroes that to hide the
    // indicator, and a zeroed timestamp would wave the next write through.
    writtenAt: v.optional(v.number()),
    // Whispers: set while the user types in whisper mode; the typing queries
    // return such a row only to the people on this list.
    whisperTo: v.optional(v.array(v.id("users"))),
    // Name and face resolve from `profiles` by `userId` (the denormalized
    // `userName` / `avatarStorageId` / `avatarVisibility` copies are gone).
  })
    // No standalone `by_room` — `by_room_user` alone serves every
    // "typing indicators in this room" read as a prefix scan on `roomId`.
    .index("by_room_user", ["roomId", "userId"])
    // Account teardown clears every room this user was typing in.
    .index("by_user", ["userId"])
    // Retention sweep (retention.ts): rows idle for a day.
    .index("by_updated", ["updatedAt"])
    // The typing queries read only LIVE rows: a range above now - TTL.
    .index("by_room_updated", ["roomId", "updatedAt"]),

  friendRequestMessages: defineTable({
    requestId: v.id("friendships"),
    userId: v.id("users"),
    content: v.string(),
    createdAt: v.number(),
  })
    .index("by_request", ["requestId"])
    .index("by_user", ["userId"]),

  // 1:1 voice/video calls. Peer-to-peer WebRTC; this table only tracks the
  // call session lifecycle. The actual SDP/ICE signaling rides on callSignals.
  calls: defineTable({
    callerId: v.id("users"),
    calleeId: v.id("users"),
    roomId: v.id("rooms"),
    type: v.string(),            // "audio" | "video"
    status: v.string(),          // "ringing" | "active" | "ended" | "rejected" | "missed" | "cancelled" | "failed"
    startedAt: v.number(),
    acceptedAt: v.optional(v.number()),
    endedAt: v.optional(v.number()),
    // Which callee device currently holds the active WebRTC connection.
    // Set when the call is accepted; updated on handoff. Sibling devices
    // watch this through `activeCallForUser` to render the global "Move
    // call here" pill (pill renders when this !== my deviceId).
    acceptingDeviceId: v.optional(v.string()),
    // The caller-side twin of `acceptingDeviceId`: which of the CALLER's
    // devices holds the call. Sent by `initiate` (or learned from the
    // caller's first signal on older clients); moved by a caller handoff.
    // `consumeSignals` reads both so a sibling device can't eat a signal
    // meant for the device actually on the call.
    callerDeviceId: v.optional(v.string()),
    // Set by `heartbeat` while status is "active"; `gcStuckActive` treats a
    // stale value as an abandoned call (crash, dead battery, OS jetsam) that
    // neither side ever explicitly ended.
    lastHeartbeatAt: v.optional(v.number()),
    // Devices that reported their native call card (CallKit /
    // ConnectionService) for this call gone — `ackNativeDismissed`. The
    // grace-delayed `taken` push skips them (see `scheduleTakenPush`).
    dismissedDeviceIds: v.optional(v.array(v.string())),
    // When a callee device first reported its ringer up (`markRinging`):
    // the line between the caller's "calling" and "ringing". Unset while
    // the push is still on its way, or if it never landed anywhere.
    ringingAt: v.optional(v.number()),
    // The `call:` chat bubble (docs/design/calls.md). Stored so every
    // terminal path settles it by id instead of searching the room.
    messageId: v.optional(v.id("messages")),
    // Device moves while active, so the call details can say "moved from
    // iPhone to Mac". Capped at 20 so a flapping client cannot grow the row.
    handoffs: v.optional(v.array(v.object({ at: v.number(), platform: v.string() }))),
  })
    .index("by_callee_status", ["calleeId", "status"])
    .index("by_caller_status", ["callerId", "status"])
    .index("by_status_started", ["status", "startedAt"])
    // gcStuckActive's sweep: unset lastHeartbeatAt sorts before every set
    // value, so `eq(status).lt(lastHeartbeatAt, cutoff)` yields exactly the
    // never-beat + stale-beat rows without scanning healthy calls.
    .index("by_status_heartbeat", ["status", "lastHeartbeatAt"])
    // Account teardown needs every call regardless of status; the pair above
    // is status-scoped.
    .index("by_caller", ["callerId"])
    .index("by_callee", ["calleeId"])
    // Room teardown: the live (ringing / active) calls in one room.
    .index("by_room_status", ["roomId", "status"]),

  // One row per person per call, written once when the call ends (the Calls
  // tab and its stats). Append-only apart from the owner's own quality report,
  // so subscribing to it stays cheap, unlike `calls` which heartbeats.
  // Chat folders (docs/design/chat-folders.md): the user's own named views
  // of the chat list. One row per folder, at most 10 per user, written only
  // when the user edits a folder. Synced so a folder made on the phone is on
  // the Mac. Room ids are soft: a room the user left is skipped on read and
  // pruned on the next save.
  chatFolders: defineTable({
    userId: v.id("users"),
    order: v.number(),
    name: v.string(),
    emoji: v.optional(v.string()),
    // Index into the app's tag palette; unset means no tag on chat rows.
    color: v.optional(v.number()),
    dms: v.boolean(),
    groups: v.boolean(),
    excludeMuted: v.boolean(),
    excludeRead: v.boolean(),
    excludeArchived: v.boolean(),
    include: v.array(v.id("rooms")),
    exclude: v.array(v.id("rooms")),
    updatedAt: v.number(),
  }).index("by_user_order", ["userId", "order"]),

  // The Calls tab's favourites: people the user pinned THEMSELVES (the app
  // only ever suggests). Synced so a favourite set on the phone is there on
  // the Mac. Tiny: one row per pinned person, written only on add/remove.
  callFavorites: defineTable({
    userId: v.id("users"),
    peerId: v.id("users"),
    addedAt: v.number(),
  })
    .index("by_user_added", ["userId", "addedAt"])
    .index("by_user_peer", ["userId", "peerId"])
    .index("by_peer", ["peerId"]),

  // Contact sync opt-in (docs/design/contact-sync.md). A row means "people who
  // have my email saved may find me". One per verified sign-in email, as a hash;
  // an account with no usable email keeps a single row with `key` unset, so it
  // can still look others up. Nobody's address book is ever stored.
  // Growth (R14): at most 2 rows per opted-in account, cascades with it.
  contactKeys: defineTable({
    userId: v.id("users"),
    key: v.optional(v.string()),
  })
    .index("by_key", ["key"])
    .index("by_user", ["userId"]),

  callLog: defineTable({
    userId: v.id("users"),            // whose history this is
    roomId: v.id("rooms"),
    kind: v.union(v.literal("direct"), v.literal("group"), v.literal("huddle")),
    callId: v.optional(v.id("calls")),
    groupCallId: v.optional(v.id("groupCalls")),
    type: v.string(),                 // "audio" | "video"
    direction: v.union(v.literal("in"), v.literal("out")),
    // answered: I talked. missed: rang me, I never picked up (incl. caller
    // cancelled while ringing). unanswered: I called, nobody picked up.
    // declined: I declined, or they declined my call. cancelled: I called and
    // hung up before an answer.
    outcome: v.union(
      v.literal("answered"),
      v.literal("missed"),
      v.literal("unanswered"),
      v.literal("declined"),
      v.literal("cancelled"),
    ),
    peerId: v.optional(v.id("users")), // direct: the other person; group/huddle: the starter when it isn't me
    people: v.optional(v.number()),    // group/huddle: everyone who joined, me included
    startedAt: v.number(),             // ring started (huddle: huddle started)
    ringingAt: v.optional(v.number()), // direct: callee device ringer up
    answeredAt: v.optional(v.number()),
    endedAt: v.number(),
    durationMs: v.number(),            // my time connected, 0 if never
    answeredOn: v.optional(v.string()),
    handoffs: v.optional(v.array(v.object({ at: v.number(), platform: v.string() }))),
    // Filled by the client's own report after the call.
    quality: v.optional(
      v.object({
        worst: v.string(),           // "good" | "fair" | "poor"
        // One bucket per 10 s connected: 0 good, 1 fair, 2 poor. At most 360.
        samples: v.array(v.number()),
      }),
    ),
  })
    .index("by_user_started", ["userId", "startedAt"])
    // Retention sweep (retention.gcCallLog).
    .index("by_started", ["startedAt"])
    .index("by_user_outcome_started", ["userId", "outcome", "startedAt"])
    .index("by_call_user", ["callId", "userId"])
    .index("by_group_call_user", ["groupCallId", "userId"]),

  // Signaling messages between the two peers. Client subscribes by toUserId
  // and marks each delivered signal `consumed: true`. A cron cleans old rows.
  callSignals: defineTable({
    callId: v.id("calls"),
    fromUserId: v.id("users"),
    toUserId: v.id("users"),
    kind: v.string(),            // "invite" | "ringing" | "offer" | "answer" | "ice" | "ice-batch" | "state" | "bye" | "reject" | "cancel" | "taken" | "handoff-prepare" | "handoff-takeover" | "handoff-offer" | "handoff-answer" | "restart-request" | "restart-offer" | "restart-answer" | "renegotiate" | "reoffer" | "reanswer"
    payload: v.string(),         // JSON-encoded (SDP, ICE candidate, state object, …)
    createdAt: v.number(),
    consumed: v.boolean(),
    // When set, only the recipient device whose deviceId matches acts on
    // this signal — siblings of the same user ignore it. Used during
    // handoff to target a specific device. `null` keeps the original
    // broadcast-to-all-my-devices behavior.
    targetDeviceId: v.optional(v.string()),
    // The sender's deviceId. Informational — lets the recipient learn
    // which device of the peer is currently in the call so subsequent
    // signals can be device-targeted back.
    fromDeviceId: v.optional(v.string()),
    // Sealed signalling (docs/design/e2ee.html 11): base64url of an HPKE-sealed,
    // sender-signed envelope for exactly one device (`targetDeviceId` is then
    // always set). The server stores and relays the bytes and never sees the
    // SDP or ICE inside; `payload` is "{}" on such a row. Absent on every
    // plaintext row, which is all an old build ever writes or reads. No
    // reference to any other row, so nothing to rewrite on merge or deletion.
    sealed: v.optional(v.string()),
  })
    .index("by_to_unconsumed", ["toUserId", "consumed", "createdAt"])
    .index("by_call", ["callId"])
    // GC sweep: consumed rows older than the retention window, without a
    // table scan (gcConsumedSignals in calls.ts).
    .index("by_consumed", ["consumed", "createdAt"])
    // Account teardown: signals this user sent, and consumed ones addressed to
    // them (which by_to_unconsumed can't reach without scanning both values).
    .index("by_from", ["fromUserId"])
    .index("by_to", ["toUserId"]),

  // ── group calls (mesh, one active call per room) ──
  // Each participant holds a P2P PeerConnection to every other joined
  // participant; the backend is signaling + roster only, no media.
  groupCalls: defineTable({
    roomId: v.id("rooms"),
    startedBy: v.id("users"),
    type: v.string(),   // "audio" | "video"
    status: v.string(), // "active" | "ended"
    startedAt: v.number(),
    endedAt: v.optional(v.number()),
    // Devices that reported their native call card (CallKit /
    // ConnectionService) for this call gone — `ackNativeDismissed`. The
    // grace-delayed `group_taken` push skips them (see `dismissRingers`),
    // exactly as `calls.dismissedDeviceIds` does for a 1:1 call.
    dismissedDeviceIds: v.optional(v.array(v.string())),
    // Who is in the call right now, kept here by `syncJoined` on every
    // join, leave and reap (never on a heartbeat), so the chat list's
    // `liveInMyRooms` reads one row per call instead of the participant
    // rows a heartbeat patches every 15s per person. Unset on rows from
    // before it existed: those read as nobody, until their next join/leave.
    joinedUserIds: v.optional(v.array(v.id("users"))),
    // "huddle": a call that rings no one (no invitee rows, no callSignals, no
    // VoIP pushes). Absent = an ordinary ringing call.
    kind: v.optional(v.literal("huddle")),
    // When the passive "hanging out" push for this huddle went out. The
    // per-ROOM 2h cooldown reads the newest of these (`by_room_pushed`).
    pushedAt: v.optional(v.number()),
    // Who that push went to, so ending the huddle can withdraw it without
    // re-reading the room. At most 20 ids (huddle pushes skip bigger rooms).
    pushedTo: v.optional(v.array(v.id("users"))),
    // Huddles: when the starter became the only one left, and the one job
    // (3 minutes later) that ends the huddle if they still are. `aloneAt` is
    // also the job's token; both clear when someone joins.
    aloneAt: v.optional(v.number()),
    aloneJobId: v.optional(v.id("_scheduled_functions")),
    // The `call:` chat bubble of a ringing group call (never a huddle, whose
    // history line is written once at the end).
    messageId: v.optional(v.id("messages")),
    // First join by someone other than the starter, set once: it is the
    // "answered" instant, so the bubble goes live in one write and the talk
    // time is measured from it.
    firstJoinAt: v.optional(v.number()),
  })
    .index("by_room_status", ["roomId", "status"])
    // Huddle push cooldown. `pushedAt` is unset on every ringing call, so the
    // read is always bounded below with gt(…, 0).
    .index("by_room_pushed", ["roomId", "pushedAt"])
    .index("by_status", ["status", "startedAt"]),

  groupCallParticipants: defineTable({
    groupCallId: v.id("groupCalls"),
    userId: v.id("users"),
    // "invited" | "joined" | "left" | "declined" | "missed"
    // `missed` is terminal for a ring: set by `dismissRingers` the moment a
    // fan-out `group_taken` (call ended / ring timed out) is scheduled for
    // the row, so the next fan-out finds nobody and no device is ever sent
    // two dismissals for one card. A missed user can still `join` from the
    // room banner — `join` patches any existing row.
    status: v.string(),
    deviceId: v.optional(v.string()),
    invitedAt: v.number(),
    joinedAt: v.optional(v.number()),
    leftAt: v.optional(v.number()),
    // Heartbeat while joined — gcStaleGroupParticipants reaps rows whose
    // app died without calling leave(), so ghost calls can't linger.
    lastSeenAt: v.optional(v.number()),
  })
    .index("by_call", ["groupCallId"])
    .index("by_call_user", ["groupCallId", "userId"])
    .index("by_user_status", ["userId", "status"])
    // gcStaleGroupParticipants: the joined rows whose heartbeat went silent,
    // across every call, without walking the calls. Unset lastSeenAt sorts
    // lowest, so the sweep bounds the low end (and reads the unset ones apart).
    .index("by_status_seen", ["status", "lastSeenAt"]),

  // Pair-addressed signaling inside a group call. Same delivery contract as
  // callSignals: subscribe by toUserId, consume after dispatch, GC sweeps.
  groupCallSignals: defineTable({
    groupCallId: v.id("groupCalls"),
    fromUserId: v.id("users"),
    toUserId: v.id("users"),
    kind: v.string(), // "offer" | "answer" | "ice-batch" | "state" | "restart-request" | "restart-offer" | "restart-answer" | "renegotiate" | "reoffer" | "reanswer"
    payload: v.string(),
    createdAt: v.number(),
    consumed: v.boolean(),
    fromDeviceId: v.optional(v.string()),
    targetDeviceId: v.optional(v.string()),
  })
    .index("by_to_unconsumed", ["toUserId", "consumed", "createdAt"])
    .index("by_call", ["groupCallId"])
    .index("by_consumed", ["consumed", "createdAt"]),

  // Cached push-provider auth tokens, one row per provider ("apns" | "fcm").
  // APNs REQUIRES the same provider JWT be reused for 20-60 minutes —
  // signing a fresh one per push trips the TooManyProviderTokenUpdates 429
  // rate limit, which then rejects EVERY push for the key (observed as
  // "calling randomly breaks entirely under rapid testing"). keyRef pins
  // the token to the signing key so a key rotation invalidates the cache.
  pushAuthTokens: defineTable({
    provider: v.string(),
    token: v.string(),
    keyRef: v.string(),
    issuedAt: v.number(),
  }).index("by_provider", ["provider"]),

  // Latest shipped build, one row per distribution channel. `channel` matches
  // ReleaseChannel.wire on the client ("ios-testflight", "android-apk", …) —
  // the same build goes to different channels at different times, so TestFlight
  // being on 1.3.30 says nothing about what the App Store is serving.
  //
  // `updateUrl` is server-owned on purpose. A shipped 1.3.29 has to be able to
  // send its user somewhere that didn't exist when it was compiled — the App
  // Store listing isn't live yet, and Play was not even the delivery mechanism
  // when the Android APKs were built. Setting this field fixes every
  // already-installed build retroactively; the client only falls back to a
  // compiled-in default when it's absent.
  //
  // That is exactly what retired the APK: the `android-apk` row now points at
  // the migration page instead of a download, and carries the explanation in
  // `notes`. No client release was needed to do it. See DEPLOY.md →
  // "Retired: the APK".
  appReleases: defineTable({
    channel: v.string(),
    // Display version only, no "+N" build suffix — matches what the client
    // reads from PackageInfo.version and compares.
    version: v.string(),
    // Below this, the client's update prompt loses its "Later" button. Leave
    // unset unless old clients are actually broken.
    minSupported: v.optional(v.string()),
    updateUrl: v.optional(v.string()),
    notes: v.optional(v.string()),
    publishedAt: v.number(),
  }).index("by_channel", ["channel"]),

  // Which of the two interchangeable deployments — the VPS or the home server —
  // clients should be talking to. Exactly one row.
  //
  // ───────── why a table and not an env var ─────────
  //
  // It started as `SERVE_FROM`, and env vars are a perfectly good way to
  // configure a backend and a terrible way to notify one: a Convex query
  // invalidates on the DATABASE reads it made, so a query over `process.env`
  // recomputes for nobody. Clients could only learn about a move by asking
  // again, which meant a relaunch.
  //
  // A row is reactive by construction. `serverDirectory:current` reads it, every
  // client subscribes to that query, and flipping the row moves everyone inside
  // a second with no relaunch and no polling. The env vars still work as a
  // fallback for a deployment that has never had this row written — see the
  // query — so the older `npx convex env set` workflow keeps functioning.
  //
  // `key` is a literal with one legal value; it exists so the single row can be
  // fetched by index rather than by scanning.
  serverDirectory: defineTable({
    key: v.literal("current"),
    serve: v.union(v.literal("primary"), v.literal("homeserver")),
    // Address overrides. Absent means "use the pair compiled into the client",
    // which is the normal case; they exist so a host can be renamed without a
    // client release.
    primaryUrl: v.optional(v.string()),
    homeserverUrl: v.optional(v.string()),
    // Shown verbatim in the client's info sheet — "migrating the VPS", "back by
    // Sunday". The one place the operator gets to explain themselves.
    note: v.optional(v.string()),
    updatedAt: v.number(),
  }).index("by_key", ["key"]),

  // Failed-attempt counters for the credential paths: auth.login,
  // auth.resetPasswordWithRecoveryKey, auth.setRecoveryKey. Before this table
  // every one of those accepted unlimited guesses.
  //
  // Hand-rolled rather than @convex-dev/rate-limiter because this deployment
  // has no convex.config.ts and installs no components.
  //
  // Keyed by the ACCOUNT under attack, not by the caller. Convex functions
  // see no client IP, and there are no sessions, so the account is the only
  // stable subject available — and it is the right one anyway, since it is
  // what we are protecting. The cost is that one user's failures throttle
  // that account everywhere, which is the intended behaviour.
  //
  // `lockedUntil` is a TIMESTAMP, never a flag. There is no email in this app
  // and therefore no unlock mail, and no admin console — so a lockout that
  // could not expire on its own would be a permanent account loss. Every
  // lockout here heals itself.
  // Bearer sessions. Added 2026-08-25 as the foundation for real remote
  // sign-out; see DEVICES.md for the staged rollout.
  //
  // Until enforcement lands this table is WRITTEN and never READ for
  // authorization: every function still takes `userId` as a plain argument, so
  // minting a row changes no behaviour and cannot lock anyone out. That is the
  // whole point of landing it separately — a half-enforced auth layer is worse
  // than an unenforced one, and this half is the one that is safe to ship
  // alone.
  //
  // `tokenHash`, never the token. The plaintext is returned to the client
  // exactly once, at mint time, and is not recoverable from here — so a leaked
  // database snapshot is not a set of working credentials. Same reasoning the
  // `users.passwordHash` column already follows.
  //
  // `deviceId` ties a session to a `userDevices` row so the Devices screen can
  // show one list rather than two, and so "remove this device" can grow into
  // "sign this device out" without the user learning a second concept.
  sessions: defineTable({
    userId: v.id("users"),
    tokenHash: v.string(),
    deviceId: v.string(),
    createdAt: v.number(),
    lastSeenAt: v.number(),
    // Set rather than deleted, so a revoked session can answer "this was
    // signed out" instead of "no such session" — the two are indistinguishable
    // to a client and one of them is a much better error message.
    revokedAt: v.optional(v.number()),
    // Set by `whispers:markDeviceReady` on the session it was called on: the
    // build on this device draws whispers. Unset = an old build, which never
    // sees a whisper at all (sessionCore.callerDrawsWhispers). On the session,
    // not the device row, because the auth wrapper already reads this row on
    // every call, so the check costs nothing.
    whisperReady: v.optional(v.boolean()),
    // sha256 hex of the per-install `deviceSecret` the client sent at sign-in.
    // `deviceId` is NOT secret (call rosters and call rows show it to peers),
    // so on its own it cannot justify signing ANOTHER account out of a device.
    // Only two sessions carrying the same hash provably come from one install.
    // Absent on sessions from clients that predate the secret.
    deviceSecretHash: v.optional(v.string()),
    // Why the session was revoked, so `requireSession` can tell a suspension
    // from an age restriction from a deletion from a cap eviction. Absent on
    // legacy rows and plain sign-outs (those keep the owner lookup).
    revokedReason: v.optional(
      v.union(
        v.literal("suspended"),
        v.literal("age"),
        v.literal("deleted"),
        v.literal("evicted"),
      ),
    ),
  })
    // The hot path once enforcement lands: one equality probe per request.
    .index("by_token_hash", ["tokenHash"])
    .index("by_user", ["userId"])
    .index("by_user_device", ["userId", "deviceId"])
    // Live sessions on one physical device, across accounts: `mintSession`
    // revokes whoever else is still signed in on a handset when a new account
    // signs in there. `revokedAt` is optional and undefined sorts lowest, so
    // `eq("revokedAt", undefined)` ranges over exactly the live rows.
    .index("by_device", ["deviceId", "revokedAt"])
    // Bounds the sweep below. Without a GC this table and its indexes grow
    // forever — a row per sign-in, kept after revocation — and this deployment
    // shares a 1 GB box with two others and already lives in swap. Every other
    // ephemeral table here (deviceLoginRequests, callSignals, pairingCodes)
    // has had a sweep from the start; this one shipped without and should not
    // have.
    .index("by_revoked_at", ["revokedAt"])
    // Idle expiry. Live rows (`revokedAt` undefined) by `lastSeenAt`: the cron
    // revokes the stale ones; `touchSessions` refreshes only the calling session.
    .index("by_live_seen", ["revokedAt", "lastSeenAt"])
    .index("by_user_live_seen", ["userId", "revokedAt", "lastSeenAt"]),

  // One row per uploaded file someone has attached to something: who owns
  // it and what it weighs. Ownership is what stops one account attaching (and
  // later deleting) another's file; the weight feeds `uploadUsage`. A file
  // with no row here was never attached, and `files.sweepUnclaimed` reclaims
  // it. See `files.ts`.
  uploads: defineTable({
    storageId: v.id("_storage"),
    // Absent for files the server made itself (bot avatars, official stickers).
    userId: v.optional(v.id("users")),
    size: v.number(),
    // Counted against the owner's private-storage budget: media kept in a room
    // nobody else is in (Saved Messages, a room of one).
    solo: v.optional(v.boolean()),
    createdAt: v.number(),
    // `fileRefs` rows are authoritative for this file: it is freed when the
    // last one goes. Unset on files from before refs, which are released by
    // the old index checks until `fileBackfill.markTracked` flips them.
    tracked: v.optional(v.boolean()),
    // Server-owned art (official stickers): never ref'd, never freed.
    permanent: v.optional(v.boolean()),
    // Never charged to `uploadUsage` (rows adopted or backfilled later), so
    // freeing them gives nothing back.
    uncounted: v.optional(v.boolean()),
    // No refs since this time. Set at claim, cleared by the first attach;
    // `files.reapUnreferenced` frees files that stay at zero for 24 hours.
    zeroSince: v.optional(v.number()),
  })
    .index("by_storage", ["storageId"])
    .index("by_user", ["userId"])
    // `gt("zeroSince", 0)` skips the unset rows.
    .index("by_zero_since", ["zeroSince"])
    // `eq("tracked", undefined)` = still to mark.
    .index("by_tracked", ["tracked"]),

  // One row per USE of an uploaded file: this holder's field points at it.
  // A file is freed when its last ref goes (`files.releaseFile`). `holderId` is
  // the holder's `_id` as a string, deliberately not a `v.id`, since the table
  // varies. See `files.ts`.
  fileRefs: defineTable({
    storageId: v.id("_storage"),
    holderTable: v.string(),
    holderId: v.string(),
    field: v.string(),
    createdAt: v.number(),
  })
    .index("by_file_holder", ["storageId", "holderId", "field"])
    .index("by_holder", ["holderId", "field"]),

  // Progress of the one-off scan that gives every pre-refs file its ref rows
  // (`fileBackfill.ts`). One row per run, on the `integrityRuns` pattern.
  fileBackfill: defineTable({
    startedAt: v.number(),
    lastProgressAt: v.number(),
    finishedAt: v.optional(v.number()),
    status: v.union(
      v.literal("running"),
      v.literal("done"),
      v.literal("failed"),
    ),
    // Which table (index into the sorted tables holding `ref` fields) and the
    // paginate cursor inside it.
    tableIdx: v.number(),
    cursor: v.union(v.string(), v.null()),
    restarts: v.number(),
    pages: v.number(),
    rowsScanned: v.number(),
    inserted: v.number(),
    existed: v.number(),
    missingFile: v.number(),
    // Mark phase (`fileBackfill.markTracked`), after the scan is done and
    // verified. `markedAt` is set when every untracked file has been marked;
    // `files.reapUnreferenced` stays inert until it is.
    markedAt: v.optional(v.number()),
    marked: v.optional(v.number()),
    // Of those, files with no refs, scheduled for the reaper.
    queuedForReap: v.optional(v.number()),
  }).index("by_status", ["status"]),

  // Running totals per user, so a quota check is one read. See `files.ts`.
  uploadUsage: defineTable({
    userId: v.id("users"),
    totalBytes: v.number(),
    soloBytes: v.number(),
    dayStart: v.number(),
    dayBytes: v.number(),
  }).index("by_user", ["userId"]),

  // Staff handles of deleted accounts; never registrable again. See
  // `retiredHandles.ts`.
  retiredHandles: defineTable({
    username: v.string(),
    retiredAt: v.number(),
  }).index("by_username", ["username"]),

  // Who an admin removed from a room, and until when they can't walk back in
  // through the public door or a link. An explicit invite or an approved
  // join request still lets them in: that is an admin choosing again.
  roomBans: defineTable({
    roomId: v.id("rooms"),
    userId: v.id("users"),
    until: v.number(),
  })
    .index("by_room_user", ["roomId", "userId"])
    // Account teardown: a deleted user's bans go with them.
    .index("by_user", ["userId"])
    // Expiry sweep. `until` is required, so unlike an optional field there is
    // no undefined-sorts-lowest trap here; the sweep still bounds both ends.
    .index("by_until", ["until"]),

  // Fixed-window call counters for `rateLimit.consume`. One row per key.
  rateBuckets: defineTable({
    key: v.string(),
    windowStart: v.number(),
    count: v.number(),
  })
    .index("by_key", ["key"])
    .index("by_window", ["windowStart"]),

  // The cursors `files.sweepUnclaimed` and `files.repairRefs` resume from.
  uploadSweep: defineTable({
    cursor: v.number(),
    // Set by `files.liftEpoch`: pre-epoch files are swept from then on.
    liftedAt: v.optional(v.number()),
    // `files.repairRefs` resumes from this `deletionCore.cursorOf` string.
    refCursor: v.optional(v.string()),
  }),

  // Files deleted from storage whose public URL must leave the CDN cache.
  // See cdnPurge.ts.
  cdnPurges: defineTable({
    url: v.string(),
    enqueuedAt: v.number(),
    attempts: v.number(),
    lastError: v.optional(v.string()),
  }).index("by_enqueuedAt", ["enqueuedAt"]),

  // Singleton: whether a cdnPurge.drain is already scheduled, so a burst of
  // deletes schedules one drain, not one per file.
  cdnPurgeState: defineTable({
    scheduledAt: v.optional(v.number()),
  }),

  authAttempts: defineTable({
    key: v.string(), // "login:<userId>" | "recovery:<userId>"
    failures: v.number(),
    windowStartedAt: v.number(),
    lockedUntil: v.optional(v.number()),
    updatedAt: v.number(),
  })
    .index("by_key", ["key"])
    .index("by_updatedAt", ["updatedAt"]),

  // Apple / Google identities attached to an account.
  //
  // A separate table rather than columns on `users` because one account may
  // carry both providers, and because the hot lookup is provider+subject → user
  // (sign-in), which wants its own index.
  //
  // KEYED ON `subject`, NEVER ON EMAIL. Apple stops sending the email after the
  // first authorization and its private-relay addresses are not stable identity,
  // so email is stored for display only. Matching an inbound identity to an
  // existing account by email would also be an account-takeover path — two
  // providers can assert the same unverified address. Attaching a provider to an
  // existing account is therefore always an explicit, password-gated act
  // (`socialAuth.link`), never an automatic merge.
  //
  // Uniqueness on (provider, subject) is PROCEDURAL, like `users.by_username` —
  // Convex has no unique constraints. Same accepted race as `auth.signup`.
  // Provider identities of accounts that were SUSPENDED when they deleted
  // themselves. The purge removes `socialIdentities`, so without this a banned
  // person deletes the account and signs up again with the same Apple or Google
  // ID. Only a hash of "provider:subject" is kept (never the subject, never an
  // email: Apple's relay addresses are per-app and email is display-only, see
  // socialIdentities). Checked at social sign-in, sign-up and link.
  //
  // Password accounts have no provider identity, so `suspendAccount` also
  // records hashes of the install's `deviceSecret` ("device:<sha256>") and of
  // the account email if one was kept ("email:<lowercased>"), tagged with
  // `userId` so lifting the ban removes exactly those rows. Deleting the
  // account never lifts them (the deletion path is add-only, and an unban
  // skips a deleted account), so they become permanent. Social-identity rows
  // written by the purge carry no `userId`. Checked at signup only.
  bannedIdentities: defineTable({
    hash: v.string(),
    createdAt: v.number(),
    userId: v.optional(v.id("users")),
  })
    .index("by_hash", ["hash"])
    .index("by_user", ["userId"]),

  // A merge the app offered after linking a sign-in that already belongs to
  // another account (docs/design/account-merge.md, "In app"). The verified
  // provider token was the proof of owning `otherUserId`; the offer lets
  // `userId` confirm it, keeping either account, for OFFER_TTL_MS. One per
  // user (a new offer replaces the old); deleted on use, on dismiss or by
  // the expiry job scheduled with it.
  mergeOffers: defineTable({
    userId: v.id("users"),
    otherUserId: v.id("users"),
    provider: v.string(),
    createdAt: v.number(),
    expiresAt: v.number(),
  }).index("by_user", ["userId"]),

  socialIdentities: defineTable({
    provider: v.string(), // "apple" | "google"
    subject: v.string(), // the provider's `sub` claim
    userId: v.id("users"),
    email: v.optional(v.string()),
    isPrivateRelay: v.optional(v.boolean()),
    // The provider's `email_verified`. Absent on rows written before
    // 2026-12-25; see `contactKeysCore.isUsableEmail` for how those are read.
    emailVerified: v.optional(v.boolean()),
    createdAt: v.number(),
    lastUsedAt: v.number(),
    // Apple only, and the reason `socialAuth.signIn` bothers to exchange the
    // authorization code at all: Apple requires that deleting an account also
    // revokes the token (TN3194), and revocation needs a refresh token.
    //
    // Apple returns a fresh authorization code on EVERY authorization, so this
    // is not strictly one-shot — but this app's sessions never expire, so a user
    // who signed in once may never present another code. Capture it the first
    // time or you may not get another chance for that user.
    appleRefreshToken: v.optional(v.string()),
    appleRefreshCheckedAt: v.optional(v.number()),
  })
    .index("by_provider_subject", ["provider", "subject"])
    .index("by_user", ["userId"]),

  // ── In-chat games ─────────────────────────────────────────────────────────
  //
  // One row per game played inside a room: tic-tac-toe in a DM, Connect Four
  // in a group with friends watching. Nothing here touches `gameResults`,
  // `gameRecords` or a streak — chat games are for fun and the daily boards
  // are the ranked ones, and keeping the two in separate tables is what makes
  // that a property of the schema rather than a promise.
  //
  // The chat card is a `messages` row of type "game" whose `content` is the
  // game's name, so a transcript, a preview, a reply quote and an old client
  // all degrade to a readable line; this row is its live body, found
  // `by_message`. The card never changes after it is sent — every move
  // patches THIS row, never `messages` or `roomMembers`, so a game does not
  // refire the room's transcript or anybody's room list.
  //
  // The rules live in `turnGames/<game>.ts` and nowhere else on the server:
  // `state` changes only through that module's `apply`, called by
  // `matches.move`. See `matches.ts` for the invariants every mutation keeps.
  //
  // PARTY games (`partyGames/<game>.ts`: Liar's Dice, Imposter, Puzzle Race)
  // use this same row, lobby and seats, but have secrets. For them `state` is
  // the rules' PUBLIC view only; the full state lives in `matchHidden`, which
  // no public query returns.
  matches: defineTable({
    roomId: v.id("rooms"),
    // The card (a `game` message): a live game's lobby and anchor. Absent on
    // a turn by turn game started by `matches.startTurns`, which has no card:
    // its moves are `gameMove` bubbles pointing at it, and its anchor is the
    // room (see "What anchors a game" in `matches.ts`). Async games made by
    // older builds through `matches.create` still have one.
    messageId: v.optional(v.id("messages")),
    // A `turnGames` or `partyGames` registry id (the two never overlap).
    game: v.string(),
    // "live": everyone at the board at once, paused when someone leaves.
    // "async": a DM game played a move at a time, the other player told by a
    // push, with a deadline on every turn.
    mode: v.string(),
    // "lobby" → "active" ⇄ "paused" → "finished" | "abandoned".
    // A lobby exists only in live mode; an async game is born active.
    status: v.string(),
    // Seat index = position. Names are denormalized at sit-down so the card
    // never reads `users`, whose rows the presence heartbeat patches.
    seats: v.array(
      v.object({
        userId: v.id("users"),
        name: v.string(),
        // Lobby only: tapped "I'm ready".
        ready: v.optional(v.boolean()),
        // Lobby only: what this seat has chosen so far, shown live to the
        // other seat (`matches.setPick`). Jungle Fist: `pick` is the fighter
        // id and `stage` (host seat only) the stage id. A preview, never the
        // authority: the game still swaps picks phone to phone when it starts,
        // and starting a game drops both fields.
        pick: v.optional(v.number()),
        stage: v.optional(v.number()),
        // Live only: left the screen or the app. Pauses the game.
        away: v.optional(v.boolean()),
        // Forfeited mid-game in a game of more than two. Their turns are
        // played for them so the others can finish; see `autoplayOut`.
        out: v.optional(v.boolean()),
        // Party games: this seat has nothing left to do (out of dice,
        // finished the race). Its absence pauses and forfeits nothing.
        done: v.optional(v.boolean()),
      }),
    ),
    // The rules module's encoded position, and the number of moves applied
    // to it. `seq` is also the idempotency fence: a move names the `seq` it
    // was made against, and a stale one is refused rather than reapplied.
    // Party games: the rules' `publicView` JSON, never the full state.
    state: v.optional(v.string()),
    seq: v.number(),
    // Party games: the `seq` at which the current phase began. An action
    // made against an older `seq` is stale only if it predates this (see
    // `PartyRules.phaseKey`), so people voting at once do not trip each other.
    phaseSeq: v.optional(v.number()),
    // Party games: the creator's variant (`PartyOptions` as JSON), kept so a
    // rematch plays the same one.
    options: v.optional(v.string()),
    // Denormalized from `state` on every write, for "your move" lookups
    // without decoding anything.
    turnSeat: v.optional(v.number()),
    turnUserId: v.optional(v.id("users")),
    // The move that produced `state`, so a board can highlight it and replay
    // a multi-jump along its real route rather than inferring it.
    lastMove: v.optional(v.string()),
    createdBy: v.id("users"),
    createdAt: v.number(),
    startedAt: v.optional(v.number()),
    lastMoveAt: v.number(),
    finishedAt: v.optional(v.number()),
    // Live: when a pause turns into forfeits. Async: when the player to move
    // forfeits. Every deadline is also a scheduled job fenced on `seq` or
    // `pauseEpoch`, so this field is for display; the job is the authority.
    deadlineAt: v.optional(v.number()),
    // Bumped every time a live game pauses, so a grace timer from an earlier
    // pause cannot end a later one.
    pauseEpoch: v.optional(v.number()),
    // Party games: when the current pause began. The game's clock is frozen
    // there, and on resume every timer in the state moves by the time lost.
    pausedAt: v.optional(v.number()),
    // Async: the last time the waiting player sent a nudge.
    nudgedAt: v.optional(v.number()),
    // Room members watching the board right now, recounted by the liveness
    // job from `matchPresence` and written only when it changes.
    watching: v.optional(v.number()),
    // Who they are, in the order they arrived, at most [WATCHERS_SHOWN]: the
    // faces over the board. Written with `watching`, by the same job.
    watchers: v.optional(v.array(v.id("users"))),
    // Somebody asking to take a seat from its holder. One at a time.
    seatRequest: v.optional(
      v.object({
        userId: v.id("users"),
        name: v.string(),
        seat: v.number(),
        at: v.number(),
      }),
    ),
    // A draw offered at `seq`, dead the moment another move lands.
    drawOffer: v.optional(v.object({ seat: v.number(), seq: v.number() })),
    // The last draw offer that was declined: its seat may not offer again
    // until two more moves have been played (`matches.offerDraw`).
    drawDeclined: v.optional(v.object({ seat: v.number(), seq: v.number() })),
    // A request to take back `seat`'s last move, standing at `seq` and dead
    // the moment another move lands, like `drawOffer`.
    takebackOffer: v.optional(v.object({ seat: v.number(), seq: v.number() })),
    // The last takeback request that was declined: not asked again at `seq`.
    takebackDeclined: v.optional(
      v.object({ seat: v.number(), seq: v.number() }),
    ),
    // Takebacks granted per seat (index = seat), capped per game.
    takebacks: v.optional(v.array(v.number())),
    // Async duel: one player asking the other to play it live, right now.
    // `at` is when; the request is dead [LIVE_REQUEST_TTL_MS] later with no
    // job to clear it (readers and `answerLive` compare `at` to the clock).
    liveRequest: v.optional(v.object({ seat: v.number(), at: v.number() })),
    // The last go-live request that was declined, so it is not asked again at
    // once (`matches.requestLive`).
    liveDeclined: v.optional(v.object({ seat: v.number(), at: v.number() })),
    // Set when an async game was switched to live by consent. Such a game is
    // a TEMPORARY live session: when the pause runs out it goes back to
    // async instead of forfeiting, and its moves still land in the transcript.
    // Cleared on that revert; kept on a finish so no "you lost" push goes to
    // a player who was looking at the board.
    wentLiveAt: v.optional(v.number()),
    // How it ended. `winner` is a seat; absent with `draw` true is a draw;
    // both absent on an abandoned game.
    winner: v.optional(v.number()),
    // A TEAM win (Imposter's crew): every winning seat, with `winner` absent.
    // Never set together with `winner`; a client that predates it reads such
    // a game as having no single winner, which is true.
    winners: v.optional(v.array(v.number())),
    draw: v.optional(v.boolean()),
    // "win" | "draw" | "resign" | "timeout" | "left" | "abandoned", or a
    // party game's own reason ("escaped", "caught", "time", …).
    reason: v.optional(v.string()),
  })
    // The room's games: "is one already live here", and the card list.
    .index("by_room_status", ["roomId", "status"])
    .index("by_message", ["messageId"])
    // "Games where it is your move", for the room list's dot.
    .index("by_turn_user_status", ["turnUserId", "status"])
    // Retention sweep (retention.ts): finished games past 90 days.
    .index("by_status_finished", ["status", "finishedAt"]),

  // Every move ever applied, in order. History and idempotency: a resent move
  // carries the `clientMoveId` it was first sent with, and finding it here is
  // how `matches.move` tells a retry from a stale tap. Nobody subscribes to
  // this table.
  matchMoves: defineTable({
    matchId: v.id("matches"),
    seq: v.number(),
    // -1 for a party game's timer tick that acts for no seat in particular.
    seat: v.number(),
    // Absent only on such a tick.
    userId: v.optional(v.id("users")),
    move: v.string(),
    clientMoveId: v.optional(v.string()),
    // Played by the server for a seat that had forfeited (see `out`).
    auto: v.optional(v.boolean()),
    // An async move's chat bubble (`messages.gameMove`), so deleting the
    // game's card can take its moves out of the transcript too, without an
    // index on the (large) messages table.
    messageId: v.optional(v.id("messages")),
    at: v.number(),
  })
    .index("by_match_seq", ["matchId", "seq"])
    .index("by_match_client", ["matchId", "clientMoveId"])
    // A deleted move bubble clears its pointer (SET NULL).
    .index("by_message", ["messageId"]),

  // Who has a live game's screen open, refreshed by a heartbeat. In its own
  // table, read only by the liveness job and never by a subscribed query, so
  // a beat every few seconds per viewer re-delivers nothing to anybody.
  matchPresence: defineTable({
    matchId: v.id("matches"),
    userId: v.id("users"),
    lastBeatAt: v.number(),
  })
    .index("by_match_user", ["matchId", "userId"])
    // Account teardown and leaving a room: delete this user's heartbeats.
    .index("by_user", ["userId"]),

  // Jungle Fist WebRTC signalling (offer, answer, ICE) between the two seats
  // of a live `fight` match. The fight's inputs never come here: they go phone
  // to phone over the data channel this sets up. A row is deleted when its
  // recipient consumes it, so the table holds only the few in flight; what a
  // dead connection leaves goes with the match (eraseMatch / the match job).
  fightSignals: defineTable({
    matchId: v.id("matches"),
    fromUserId: v.id("users"),
    toUserId: v.id("users"),
    // The sending device, so a peer locks onto ONE device of the other user.
    fromDeviceId: v.optional(v.string()),
    kind: v.string(), // "offer" | "answer" | "ice" | "bye"
    payload: v.string(), // JSON, capped in fightSignals.send
    createdAt: v.number(),
  })
    // The recipient's subscription: this match's rows addressed to me.
    .index("by_match_to", ["matchId", "toUserId"])
    // Account deletion: rows addressed to the user.
    .index("by_to", ["toUserId"]),

  // A party game's FULL state, secrets included (every player's dice, the
  // Imposter's word and who the imposter is). One row per party match,
  // written alongside every change to `matches.state`.
  //
  // NEVER returned by a public query, and never joined into one: a player
  // reads only their own slice, through `matches.mySecret`, which runs it
  // through the rules' `privateView` for the caller's seat. Kept out of the
  // `matches` row itself so that no reader of that row, current or future,
  // can leak it by forgetting to strip a field.
  matchHidden: defineTable({
    matchId: v.id("matches"),
    state: v.string(),
  }).index("by_match", ["matchId"]),

  // State of the paged reference-integrity scan (`integrity.ts`). One row per
  // run; the scan walks one table page by page and keeps its place here.
  // The counters live in `integrityCounts`, one row per (run, table).
  integrityRuns: defineTable({
    startedAt: v.number(),
    // Bumped by every page; a running row silent for 30 minutes is stalled.
    lastProgressAt: v.number(),
    finishedAt: v.optional(v.number()),
    status: v.union(
      v.literal("running"),
      v.literal("done"),
      v.literal("failed"),
    ),
    // Which table (index into the sorted list of tables that hold references)
    // and the paginate cursor inside it.
    tableIdx: v.number(),
    cursor: v.union(v.string(), v.null()),
    pageSize: v.optional(v.number()),
    // Times a stalled run was resumed; three strikes and it is marked failed.
    restarts: v.number(),
    pages: v.number(),
    rowsScanned: v.number(),
  }).index("by_status", ["status"])
    .index("by_started", ["startedAt"]),

  // Per-table counters of a run, split out of `integrityRuns` so a page
  // rewrites only its own table's small row, not every path's. An array and
  // not a record because keys ("table.path") hold characters ("[]") Convex
  // field names do not allow.
  integrityCounts: defineTable({
    runId: v.id("integrityRuns"),
    table: v.string(),
    counts: v.array(
      v.object({
        key: v.string(),
        checked: v.number(),
        dangling: v.number(),
        // Dangling, but on a short-lived row younger than the grace period.
        inGrace: v.number(),
        examples: v.array(v.string()),
      }),
    ),
  }).index("by_run_table", ["runId", "table"]),

  // Teardown jobs for parents with big histories (docs/data-integrity-phase2-design.md).
  // One row per `[kind, targetId]`; `deletions.step` walks the kind's plan
  // (`deletionPlans.planFor`) a bounded page at a time, persisting where it is
  // here, and deletes the parent last. `targetId` is a string because the
  // parent is usually gone by the time the sweep ends.
  deletions: defineTable({
    kind: v.union(
      v.literal("user"),
      v.literal("room"),
      v.literal("message"),
      v.literal("moment"),
      v.literal("match"),
      v.literal("comment"),
      // Not a delete: an account merge (`accountMergeCore`). `targetId` is
      // the source account, `args.into` the survivor.
      v.literal("mergeUser"),
    ),
    targetId: v.string(),
    state: v.union(
      v.literal("running"),
      v.literal("done"),
      v.literal("failed"),
    ),
    // The plan step the job is on, and its paginate cursor (null: none).
    stepId: v.string(),
    cursor: v.union(v.string(), v.null()),
    // user {avatarStorageId?, suspended?}; room {avatarStorageId?, system?};
    // message {deletedStorageIds?}; match {skipBubbles?};
    // mergeUser {into, pass, passFixes, passKeys, rooms, folds}.
    args: v.optional(v.record(v.string(), v.any())),
    // self | guardian | lastMember | blockDm | cutoff | owner | staffMerge | linkMerge
    reason: v.optional(v.string()),
    createdAt: v.number(),
    lastProgressAt: v.number(),
    finishedAt: v.optional(v.number()),
    // Cron re-drives; also the chain "generation" a stale `step` checks.
    restarts: v.number(),
    // Consecutive failures, reset on success.
    attempts: v.number(),
    // At most 200 chars, ids only.
    lastError: v.optional(v.string()),
    // Rows whose isolated work failed once (capped at 20), and rows given up
    // on after failing twice (capped at 50, ids only). A job finishes with
    // its skipped rows left behind and tells staff; see `deletionCore.runRow`.
    failedRows: v.optional(v.array(v.string())),
    skipped: v.optional(v.array(v.string())),
    pages: v.number(),
    writes: v.number(),
  })
    .index("by_target", ["kind", "targetId"])
    .index("by_state_progress", ["state", "lastProgressAt"])
    .index("by_state_finished", ["state", "finishedAt"]),

  // ── Presence (Phase 5) ────────────────────────────────────────────────────

  // Who is online. Changes ONLY on a status transition, so the `forUsers`
  // subscribers re-run a handful of times a day per user, not every beat.
  // `lastSeen` is absent while online and set when the user leaves the
  // foreground (or the sweep demotes them, to the last beat). The two level
  // fields copy `users.visibility.status/lastSeen`; absent = "friends".
  presence: defineTable({
    userId: v.id("users"),
    status: v.union(v.literal("online"), v.literal("away"), v.literal("offline")),
    lastSeen: v.optional(v.number()),
    statusLevel: v.optional(v.string()),
    lastSeenLevel: v.optional(v.string()),
  }).index("by_user", ["userId"]),

  // The 90 s liveness write. Nothing subscribes to this table; only the sweep
  // reads it, which is the whole point of splitting it from `presence`.
  presenceBeats: defineTable({
    userId: v.id("users"),
    beatAt: v.number(),
    live: v.boolean(),
  })
    .index("by_user", ["userId"])
    .index("by_live_beat", ["live", "beatAt"]),

  // The device a person is chatting on right now, so their OTHER devices'
  // notifications arrive quietly. One row per person; nothing subscribes.
  // See engagement.ts.
  deviceEngagement: defineTable({
    userId: v.id("users"),
    deviceId: v.string(),
    at: v.number(),
  })
    .index("by_user", ["userId"])
    // Retention sweep (retention.gcDeviceEngagement).
    .index("by_at", ["at"]),

  // Phase 6: the one place a person's name and face live for readers. Written
  // by profilesCore.syncProfile in the same transaction as every `users` change
  // to those fields; a deleted account keeps a tombstone (deleted: true, name
  // and username empty, no avatar). `avatarLevel` copies users.visibility.avatar.
  profiles: defineTable({
    userId: v.id("users"),
    name: v.string(),
    username: v.string(),
    avatarStorageId: v.optional(v.id("_storage")),
    avatarLevel: v.optional(v.string()),
    // B6: copy of users.visibility.feed/points/puzzle/pointsPast (stored values
    // only, absent key = default), so feed:board needs no users read. The OBJECT
    // being present means "synced"; absent = not backfilled yet, readers fall
    // back to the users row. Kept by profilesCore.syncProfile.
    feedLevels: v.optional(
      v.object({
        feed: v.optional(v.string()),
        points: v.optional(v.string()),
        puzzle: v.optional(v.string()),
        pointsPast: v.optional(v.string()),
      }),
    ),
    deleted: v.optional(v.boolean()),
    isSystem: v.optional(v.boolean()),
    updatedAt: v.number(),
  }).index("by_user", ["userId"]),

  // ── E2EE (docs/design/e2ee.html 6.1, reference integrity in section 7) ─────
  // Rule E1: every relationship is a v.id; the only string id is
  // e2eeDevices.deviceId (the install id) and nothing hangs off it.
  // Byte columns are v.bytes(), never base64.

  // One per user: the account signing key (ASK) public half, and the
  // phrase-wrapped ASK/AK blobs for recovery. Created once.
  e2eeAccounts: defineTable({
    userId: v.id("users"),
    askPublic: v.bytes(),
    askVersion: v.number(),
    createdAt: v.number(),
    phraseWrappedAk: v.optional(v.bytes()),
    phraseWrappedAsk: v.optional(v.bytes()),
    // Set by e2ee.resetAccount (new ASK, no recovery): the audit trail the
    // safety-number notices (e2ee.html 4.2/15) will read.
    resetAt: v.optional(v.number()),
  }).index("by_user", ["userId"]),

  // One per install. Tombstoned on revoke (E2/E3), deleted when no leaf points
  // at it (gcE2eeDevices) or with the account.
  e2eeDevices: defineTable({
    userId: v.id("users"),
    deviceId: v.string(),
    sigPublic: v.bytes(),
    hpkePublic: v.bytes(),
    credential: v.bytes(),
    platform: v.string(),
    createdAt: v.number(),
    revokedAt: v.optional(v.number()),
    revokedReason: v.optional(v.string()),
  })
    .index("by_user_device", ["userId", "deviceId"])
    .index("by_user_live", ["userId", "revokedAt"])
    .index("by_revoked", ["revokedAt"]),

  // At most 100 per device; deleted when claimed.
  e2eeKeyPackages: defineTable({
    deviceKeyId: v.id("e2eeDevices"),
    kp: v.bytes(),
    lastResort: v.boolean(),
  }).index("by_device", ["deviceKeyId"]),

  // One active group per room (or per friend request until it is accepted).
  mlsGroups: defineTable({
    roomId: v.optional(v.id("rooms")),
    requestId: v.optional(v.id("friendships")),
    status: v.union(v.literal("active"), v.literal("retired")),
    epoch: v.number(),
    groupInfo: v.bytes(),
    suite: v.number(),
    pendingRemovals: v.number(),
    lastCommitAt: v.number(),
  })
    .index("by_room_status", ["roomId", "status"])
    .index("by_request", ["requestId"]),

  mlsCommits: defineTable({
    groupId: v.id("mlsGroups"),
    epoch: v.number(),
    commit: v.bytes(),
    senderDeviceKeyId: v.id("e2eeDevices"),
  }).index("by_group_epoch", ["groupId", "epoch"]),

  // The server's view of the ratchet tree, so it can enforce the roster.
  mlsLeaves: defineTable({
    groupId: v.id("mlsGroups"),
    deviceKeyId: v.optional(v.id("e2eeDevices")),
    userId: v.optional(v.id("users")),
    leafIndex: v.number(),
    removalPending: v.boolean(),
  })
    // [groupId, leafIndex]: a commit finds or rejects a leaf by index with one probe.
    .index("by_group", ["groupId", "leafIndex"])
    .index("by_device", ["deviceKeyId"])
    // [userId, groupId]: the first field is the cascade path, the second makes
    // "this user's leaves in this group" (membership writers) one exact probe.
    .index("by_user", ["userId", "groupId"])
    .index("by_group_pending", ["groupId", "removalPending"]),

  mlsWelcomes: defineTable({
    targetDeviceKeyId: v.id("e2eeDevices"),
    groupId: v.id("mlsGroups"),
    welcome: v.bytes(),
    createdAt: v.number(),
  })
    .index("by_target", ["targetDeviceKeyId"])
    .index("by_group", ["groupId"])
    .index("by_created", ["createdAt"]),

  e2eeHistoryKeys: defineTable({
    userId: v.id("users"),
    groupId: v.id("mlsGroups"),
    epoch: v.number(),
    wrapped: v.bytes(),
  })
    .index("by_user_group_epoch", ["userId", "groupId", "epoch"])
    .index("by_group", ["groupId"]),
});
