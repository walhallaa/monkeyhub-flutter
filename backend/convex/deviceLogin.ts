import { internalMutation } from "./dbHooks";
import { mutation, publicMutation, publicQuery, query } from "./functions";
import { mintSession } from "./sessionCore";
import { v } from "convex/values";
import type { Doc, Id } from "./_generated/dataModel";
import type { MutationCtx } from "./_generated/server";
import {
  assertNotLocked,
  clearFailures,
  consume,
  noteFailure,
  refusal,
} from "./rateLimit";

/**
 * QR / short-code sign-in for a signed-out web or desktop client — the
 * "scan this with your phone" pattern (WhatsApp Web, Telegram Desktop,
 * Discord). Mirrors `family.ts`'s pairing-code shape deliberately: a mint
 * step, a single-use redeem step, hashed short codes, and a short TTL. See
 * the `deviceLoginRequests` comment in schema.ts for why this is its own
 * table and what each field is for.
 *
 * State machine: "pending" → "approved" | "denied" by the phone,
 * "approved" → "consumed" the instant the desktop collects its session. No
 * stored "expired" — every read/write that matters checks `expiresAt`
 * inline instead, exactly like `family.redeemPairingCode` does.
 */

/** A "someone is standing at their computer right now" flow — much shorter
 * than `family.PAIRING_TTL_MS`, which can be read aloud over a phone call. */
const REQUEST_TTL_MS = 3 * 60 * 1000;

/** Cap on the client-supplied device-info string. Shown verbatim to the
 * phone at approval time; this is hygiene against an accidental essay, not a
 * defense against anything — the string is never trusted for more than
 * display. */
const MAX_DEVICE_INFO_CHARS = 200;

/** Live requests across everyone, before creation refuses with [ERR_BUSY]. */
const MAX_LIVE_REQUESTS = 1000;
export const ERR_BUSY = "DEVICE_LOGIN_BUSY";

export const ERR_REQUEST_INVALID = "DEVICE_LOGIN_REQUEST_INVALID";
export const ERR_REQUEST_EXPIRED = "DEVICE_LOGIN_REQUEST_EXPIRED";
export const ERR_REQUEST_DENIED = "DEVICE_LOGIN_DENIED";
export const ERR_REQUEST_NOT_APPROVED = "DEVICE_LOGIN_NOT_APPROVED";
export const ERR_CODE_INVALID = "DEVICE_LOGIN_CODE_INVALID";
export const ERR_CODE_EXPIRED = "DEVICE_LOGIN_CODE_EXPIRED";
export const ERR_LINK_BAD_KEY = "DEVICE_LINK_BAD_KEY";
export const ERR_LINK_TOO_LARGE = "DEVICE_LINK_TOO_LARGE";

/** E2EE device link (docs/design/e2ee.html 8.2): a new device's HPKE public key
 * (32 B classic, 1216 B X-Wing), the QR nonce, and the sealed {ASK, AK}
 * (about 200 B). Caps are hygiene: the server only relays these bytes. */
const MAX_LINK_PUBLIC = 2048;
const MAX_LINK_NONCE = 64;
const MAX_LINK_SEALED = 4096;
const LINK_REQUESTS_PER_HOUR = 20;

function capBytes(b: ArrayBuffer, max: number): ArrayBuffer {
  if (b.byteLength === 0 || b.byteLength > max) throw new Error(ERR_LINK_TOO_LARGE);
  return b;
}

/** Same shape as `messages.mintNonce` / `problemReports.randomHex` — see the
 * note on those about why `crypto.getRandomValues` and not `Math.random`. 16
 * bytes (32 hex chars) is far more entropy than the six digits a human ever
 * has to type, which is the whole reason the QR carries this instead. */
function randomHex(bytes: number): string {
  const buf = new Uint8Array(bytes);
  crypto.getRandomValues(buf);
  return Array.from(buf, (b) => b.toString(16).padStart(2, "0")).join("");
}

const deviceLoginKey = (userId: Id<"users">) => `deviceLogin:${userId}`;

/**
 * Starts a request. Called by the desktop/web client on the login screen
 * mounting — before anyone is signed in, so this takes no identity at all.
 *
 * [codeHash] is the six-digit fallback, generated and hashed on the CALLER's
 * side the same way `family.createPairingCode` handles a pairing code —
 * plaintext never reaches this table. `requestId` is minted here instead,
 * because the QR needs far more entropy than a human ever has to type; see
 * the schema comment for why the two are not the same secret.
 */
export const createLoginRequest = publicMutation({
  args: {
    deviceInfo: v.string(),
    // Ignored. Builds before the fix sent their own code's hash, which is what
    // let a stranger pre-register codes and have a victim approve the
    // stranger's request. Accepted so those builds still get a working QR;
    // their typed code simply won't match.
    codeHash: v.optional(v.string()),
    // E2EE device link (8.2): the new device's HPKE key and the QR nonce. Set
    // together or not at all; the approver takes them from the QR, not from here.
    newDeviceHpkePublic: v.optional(v.bytes()),
    newDeviceNonce: v.optional(v.bytes()),
  },
  handler: async (ctx, { deviceInfo, newDeviceHpkePublic, newDeviceNonce }) => {
    return await insertRequest(ctx, deviceInfo, linkKeys(newDeviceHpkePublic, newDeviceNonce));
  },
});

function linkKeys(hpke?: ArrayBuffer, nonce?: ArrayBuffer) {
  if (hpke === undefined && nonce === undefined) return {};
  if (hpke === undefined || nonce === undefined) throw new Error(ERR_LINK_BAD_KEY);
  return {
    newDeviceHpkePublic: capBytes(hpke, MAX_LINK_PUBLIC),
    newDeviceNonce: capBytes(nonce, MAX_LINK_NONCE),
  };
}

async function insertRequest(
  ctx: MutationCtx,
  deviceInfo: string,
  extra: Partial<Doc<"deviceLoginRequests">>,
) {
  const now = Date.now();
  // No session exists yet, so nothing here can be per-user. A ceiling on
  // live requests keeps an anonymous loop from filling the table.
  const live = await ctx.db
    .query("deviceLoginRequests")
    .withIndex("by_expiresAt", (q) => q.gt("expiresAt", now))
    .take(MAX_LIVE_REQUESTS + 1);
  if (live.length > MAX_LIVE_REQUESTS) throw new Error(ERR_BUSY);

  // The code is minted HERE, and never collides with another live one, so
  // the row a typed code finds is always the one that code was issued for.
  let code = "";
  let codeHash = "";
  for (let attempt = 0; attempt < 10; attempt++) {
    code = randomCode();
    codeHash = await sha256Hex(code);
    const clash = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_codeHash", (q) => q.eq("codeHash", codeHash))
      .order("desc")
      .first();
    if (!clash || clash.expiresAt < now) break;
    if (attempt === 9) throw new Error(ERR_BUSY);
  }

  const requestId = randomHex(16);
  const expiresAt = now + REQUEST_TTL_MS;
  await ctx.db.insert("deviceLoginRequests", {
    requestId,
    codeHash,
    status: "pending",
    deviceInfo: deviceInfo.slice(0, MAX_DEVICE_INFO_CHARS),
    createdAt: now,
    expiresAt,
    ...extra,
  });
  return { requestId, expiresAt, code };
}

/**
 * E2EE device link for a device that is ALREADY signed in but holds no account
 * signing key (e2ee.html 8.2). Same table, same QR and phone approval as a
 * login; the row is `linkOnly`, so it can never be exchanged for a session.
 * The typed-code fallback is not offered for it (a code transfers a session,
 * not keys), so the minted code is dropped. Cost: 1 bucket read+write, the
 * live-count probe, 1 clash probe, 1 insert. Throttled per user.
 */
export const createLinkRequest = mutation({
  args: {
    deviceInfo: v.string(),
    newDeviceHpkePublic: v.bytes(),
    newDeviceNonce: v.bytes(),
  },
  handler: async (ctx, { userId, deviceInfo, newDeviceHpkePublic, newDeviceNonce }) => {
    await consume(ctx, `deviceLink:${userId}`, LINK_REQUESTS_PER_HOUR, 60 * 60 * 1000);
    const { requestId, expiresAt } = await insertRequest(ctx, deviceInfo, {
      ...linkKeys(newDeviceHpkePublic, newDeviceNonce),
      linkOnly: true,
    });
    return { requestId, expiresAt };
  },
});

/**
 * The new device's view of its own link request: status, and the sealed
 * transfer once the phone has approved. Only the user who approved can read it
 * (a stranger holding the id gets nothing), and the blob is HPKE-sealed to the
 * new device's key anyway. 1 row read per change while subscribed (3 minutes).
 */
export const getLinkTransfer = query({
  args: { requestId: v.string() },
  handler: async (ctx, { userId, requestId }) => {
    const row = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_requestId", (q) => q.eq("requestId", requestId))
      .first();
    if (!row || !row.linkOnly) return { status: "invalid" as const, sealedTransfer: null };
    if (row.status === "pending") {
      return {
        status: (row.expiresAt < Date.now() ? "expired" : "pending") as "expired" | "pending",
        sealedTransfer: null,
      };
    }
    if (row.approvedByUserId !== userId) return { status: "invalid" as const, sealedTransfer: null };
    return {
      status: row.status as "approved" | "denied" | "consumed",
      sealedTransfer: row.sealedTransfer ?? null,
    };
  },
});

/** The new device took its transfer: drop the blob and close the row. */
export const finishLinkRequest = mutation({
  args: { requestId: v.string() },
  handler: async (ctx, { userId, requestId }) => {
    const row = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_requestId", (q) => q.eq("requestId", requestId))
      .first();
    if (!row || !row.linkOnly || row.approvedByUserId !== userId) throw new Error(ERR_REQUEST_INVALID);
    await ctx.db.patch(row._id, { status: "consumed", sealedTransfer: undefined });
  },
});

/** Six digits, from the platform CSPRNG, without modulo bias worth noting. */
function randomCode(): string {
  const buf = new Uint32Array(1);
  crypto.getRandomValues(buf);
  return (100000 + (buf[0] % 900000)).toString();
}

/** Lowercase hex SHA-256, matching the client's `sha256Hash`. */
async function sha256Hex(input: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(input),
  );
  return Array.from(new Uint8Array(digest), (b) =>
    b.toString(16).padStart(2, "0"),
  ).join("");
}

/**
 * Live status of one request, keyed by `requestId`. The desktop/web client
 * subscribes to this — Convex queries are reactive by construction, so the
 * moment the phone decides, this update lands with no polling.
 *
 * Deliberately the ONLY thing this returns. No `deviceInfo`, no
 * `approvedByUserId`, and above all no session — a subscribed query's last
 * value sits in whatever is watching it (including an open devtools tab),
 * which is exactly the channel `exchangeDeviceLoginRequest` exists to avoid
 * using for the actual credential.
 */
export const getDeviceLoginRequestStatus = publicQuery({
  args: { requestId: v.string() },
  handler: async (ctx, { requestId }) => {
    const row = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_requestId", (q) => q.eq("requestId", requestId))
      .first();
    if (!row) return { status: "invalid" as const };
    if (row.status === "pending" && row.expiresAt < Date.now()) {
      return { status: "expired" as const };
    }
    return { status: row.status as "pending" | "approved" | "denied" | "consumed" };
  },
});

/**
 * Finds the pending row a phone is about to act on, from either the QR
 * (`requestId`) or the typed fallback (`codeHash`) — exactly one must be
 * set. Shared by `peekDeviceLoginRequest` and `respondToDeviceLoginRequest`
 * so the validation — and the rate limit — can't drift between "show the
 * confirmation" and "act on it": a hand-rolled client that skips the peek
 * and calls respond directly must hit the same throttle a normal one would.
 *
 * Only the `codeHash` path is throttled. `requestId` came out of a QR code;
 * guessing 32 hex characters is not a real attack surface. Guessing six
 * digits is, and unlike a pairing code — where the worst case is pairing
 * somebody else's *child* device to yourself — a wrong guess here is an
 * attempt to sign a stranger's browser into your own account, so it runs
 * behind the same failed-attempt throttle `auth.login` uses.
 */
async function resolveRequest(
  ctx: MutationCtx,
  args: {
    requestId?: string;
    codeHash?: string;
    callerId: Id<"users">;
  },
): Promise<Doc<"deviceLoginRequests"> | { __refused: string }> {
  const { requestId, codeHash, callerId } = args;
  if ((requestId == null) === (codeHash == null)) {
    // Both set or neither — a client bug, never a real user path.
    throw new Error(ERR_REQUEST_INVALID);
  }

  let row: Doc<"deviceLoginRequests"> | null;
  if (requestId != null) {
    row = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_requestId", (q) => q.eq("requestId", requestId))
      .first();
    if (!row) throw new Error(ERR_REQUEST_INVALID);
  } else {
    const key = deviceLoginKey(callerId);
    await assertNotLocked(ctx, key);
    row = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_codeHash", (q) => q.eq("codeHash", codeHash!))
      // Newest: an expired row with the same code can linger until the GC.
      .order("desc")
      .first();
    if (!row) {
      await noteFailure(ctx, key);
      return refusal(ERR_CODE_INVALID);
    }
    await clearFailures(ctx, key);
  }

  if (row.status === "pending" && row.expiresAt < Date.now()) {
    throw new Error(requestId != null ? ERR_REQUEST_EXPIRED : ERR_CODE_EXPIRED);
  }
  // Already decided (or already exchanged) — nothing left for a peek or a
  // fresh response to do with it.
  if (row.status !== "pending") {
    throw new Error(ERR_REQUEST_INVALID);
  }
  return row;
}

/**
 * Phone-side peek, before showing the "approve this device?" confirmation.
 * Read-only in spirit but a mutation in practice — the throttle in
 * [resolveRequest] has to record failures somewhere, and Convex queries
 * cannot write.
 */
export const peekDeviceLoginRequest = mutation({
  // The caller is spelled `callerId` here, so the wrapper is told to inject
  // under that name. Without this the arg stayed CLIENT-SUPPLIED and
  // trusted — on `respondToDeviceLoginRequest` that meant approving a
  // sign-in as anybody.
  identityArg: "callerId" as const,
  args: {
    callerId: v.id("users"),
    requestId: v.optional(v.string()),
    codeHash: v.optional(v.string()),
  },
  handler: async (ctx, { callerId, requestId, codeHash }) => {
    const row = await resolveRequest(ctx, { requestId, codeHash, callerId });
    if ("__refused" in row) return row;
    return { deviceInfo: row.deviceInfo };
  },
});

/**
 * Approves or denies a request, from the PHONE, authenticated as the
 * already-signed-in [callerId]. This is the only place `approvedByUserId`
 * is ever set — the desktop never chooses who it signs in as.
 */
export const respondToDeviceLoginRequest = mutation({
  // The caller is spelled `callerId` here, so the wrapper is told to inject
  // under that name. Without this the arg stayed CLIENT-SUPPLIED and
  // trusted — on `respondToDeviceLoginRequest` that meant approving a
  // sign-in as anybody.
  identityArg: "callerId" as const,
  args: {
    callerId: v.id("users"),
    approve: v.boolean(),
    requestId: v.optional(v.string()),
    codeHash: v.optional(v.string()),
    // E2EE device link (8.2): the approver's HPKE-sealed {ASK, AK}, for a row
    // whose requester sent a key. Opaque to the server.
    sealedTransfer: v.optional(v.bytes()),
  },
  handler: async (ctx, { callerId, approve, requestId, codeHash, sealedTransfer }) => {
    const row = await resolveRequest(ctx, { requestId, codeHash, callerId });
    if ("__refused" in row) return row;
    if (sealedTransfer !== undefined) {
      // Only a QR request that carried the new device's key can receive one.
      if (!approve || row.newDeviceHpkePublic === undefined || requestId === undefined) {
        throw new Error(ERR_REQUEST_INVALID);
      }
      capBytes(sealedTransfer, MAX_LINK_SEALED);
    }
    await ctx.db.patch(
      row._id,
      approve
        ? {
            status: "approved",
            approvedByUserId: callerId,
            approvedAt: Date.now(),
            ...(sealedTransfer !== undefined ? { sealedTransfer } : {}),
          }
        : { status: "denied" },
    );
  },
});

/**
 * Trades an APPROVED request for the session it names. Called by the
 * desktop/web client the instant its `getDeviceLoginRequestStatus`
 * subscription reports "approved" — see that query's doc comment for why the
 * session is handed out here and nowhere else. Single-use: the row is
 * stamped "consumed" in the same breath the session is read, so a second
 * exchange — or a replay of a captured `requestId` after the fact — gets
 * nothing.
 *
 * Returns the same `{ userId, username, name }` shape `auth.login` and
 * `family.redeemPairingCode` do, so the client's session-adoption code has
 * no idea which path it came from.
 */
export const exchangeDeviceLoginRequest = publicMutation({
  args: {
    requestId: v.string(),
    // The DESKTOP's device id — the one claiming the session, not the phone
    // that approved it. Binding it here is what puts the new sign-in in the
    // Devices list under its own name.
    deviceId: v.string(),
    // Per-install secret (64 hex chars) proving this really is the install
    // that owns `deviceId`; see `sessionCore.mintSession`. Optional so older
    // builds keep signing in.
    deviceSecret: v.optional(v.string()),
  },
  handler: async (ctx, { requestId, deviceId, deviceSecret }) => {
    const row = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_requestId", (q) => q.eq("requestId", requestId))
      .first();
    if (!row || row.linkOnly) throw new Error(ERR_REQUEST_INVALID);
    if (row.status === "denied") throw new Error(ERR_REQUEST_DENIED);
    if (row.status === "consumed") throw new Error(ERR_REQUEST_INVALID);
    if (row.status === "pending") {
      // Never approved, or it expired sitting there — either way the
      // desktop should not have called this yet; its own subscription is
      // what is supposed to gate the call.
      throw new Error(
        row.expiresAt < Date.now() ? ERR_REQUEST_EXPIRED : ERR_REQUEST_NOT_APPROVED,
      );
    }

    const user = await ctx.db.get(row.approvedByUserId!);
    if (!user) throw new Error(ERR_REQUEST_INVALID); // account deleted mid-flow

    // The sealed key transfer (if any) goes out with the session, once; it is
    // sealed to the requester's own key, so the server never reads it.
    const sealedTransfer = row.sealedTransfer ?? null;
    await ctx.db.patch(row._id, { status: "consumed", sealedTransfer: undefined });

    return {
      userId: user._id,
      username: user.username,
      name: user.name ?? user.username,
      token: await mintSession(ctx, user._id, deviceId, deviceSecret),
      sealedTransfer,
    };
  },
});

/**
 * Reaps every row past `expiresAt`, regardless of how it ended.
 *
 * Unlike `pairingCodes`/`releaseCodes` — where every row belongs to a child
 * and dies with the account, or is superseded the next time that guardian
 * mints a fresh one — a request here often belongs to nobody at all: the
 * desktop that created it may never be scanned, approved, or exchanged.
 * Nothing else in this app ever reaps that row, so unlike the two tables
 * above this one gets a real cron (see crons.ts). `expiresAt` is fixed at
 * creation no matter how the row ends, so anything past it is done one way
 * or another and safe to delete outright.
 */
export const gcExpiredDeviceLoginRequests = internalMutation({
  args: {},
  handler: async (ctx) => {
    const stale = await ctx.db
      .query("deviceLoginRequests")
      .withIndex("by_expiresAt", (q) => q.lt("expiresAt", Date.now()))
      .take(200);
    for (const r of stale) await ctx.db.delete(r._id);
  },
});
