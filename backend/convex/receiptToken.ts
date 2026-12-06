/**
 * Delivery proof that the recipient's phone can send back without signing in.
 *
 * The second tick used to need the app open: only the running app's room-list
 * subscription called `markRoomDelivered`, so a message whose push had already
 * buzzed a locked phone still read "waiting" to its sender until the app was
 * launched. The code that does run on arrival — the iOS notification
 * extension and Android's FirebaseMessagingService — has no Convex session,
 * and giving it one would mean sharing a long-lived credential with a process
 * that runs for every push.
 *
 * So the push carries its own proof. `sendAlert` signs (room, recipient,
 * message time) with a server secret and puts the signature, and the URL to
 * post it to, in that recipient's payload. The phone echoes the fields back;
 * `/receipts/delivered` (http.ts) checks the signature and moves the cursor.
 * Nothing about it is a secret on the device: the token can only ever say
 * "this person's phone got the push for this message", which is exactly what
 * the phone holding it is in a position to say. Replaying it is a no-op.
 *
 * Off — no fields added, the app-open path alone — until `RECEIPT_SECRET` is
 * set on the deployment. Both backends should carry the same value, so a token
 * minted by one is still good if the other takes the post.
 */

const enc = new TextEncoder();

function secret(): string | null {
  const s = (process.env.RECEIPT_SECRET ?? "").trim();
  return s.length > 0 ? s : null;
}

function message(roomId: string, userId: string, createdAt: string): string {
  return `${roomId}|${userId}|${createdAt}`;
}

async function key(s: string, usage: "sign" | "verify"): Promise<CryptoKey> {
  return await crypto.subtle.importKey(
    "raw",
    enc.encode(s),
    { name: "HMAC", hash: "SHA-256" },
    false,
    [usage],
  );
}

function toBase64Url(bytes: Uint8Array): string {
  let bin = "";
  for (let i = 0; i < bytes.byteLength; i++) bin += String.fromCharCode(bytes[i]);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function fromBase64Url(s: string): Uint8Array<ArrayBuffer> | null {
  try {
    const b64 = s.replace(/-/g, "+").replace(/_/g, "/");
    const bin = atob(b64 + "=".repeat((4 - (b64.length % 4)) % 4));
    const out = new Uint8Array(new ArrayBuffer(bin.length));
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  } catch {
    return null;
  }
}

/**
 * Where the phone posts the proof: this deployment's HTTP actions.
 *
 * Not `CONVEX_SITE_URL`. On the self-hosted boxes both origins are the same
 * hostname and HTTP actions answer under `/http` on it (see
 * hosting/ampere/convex-compose.yml) — the bare origin 404s. A Convex cloud
 * deployment serves them at the root of its `.convex.site` twin instead.
 * `RECEIPT_URL` overrides both, for a host laid out some third way.
 */
/**
 * Rooms with more members than this stay on one tick: no delivery reports from
 * the app, and no delivery proof in the push for the notification extension to
 * post back. Shared by `messages.ts` (the report path) and `push.ts` (proof
 * minting) so the two can't drift; mirrored client-side in
 * `ChatRepository.kDeliveryMemberLimit`.
 */
export const DELIVERY_MEMBER_LIMIT = 50;

export function receiptEndpoint(): string | null {
  const explicit = (process.env.RECEIPT_URL ?? "").trim();
  if (explicit) return explicit;
  const cloud = (process.env.CONVEX_CLOUD_URL ?? "").trim().replace(/\/+$/, "");
  if (!cloud) return null;
  try {
    const url = new URL(cloud);
    if (url.hostname.endsWith(".convex.cloud")) {
      url.hostname = url.hostname.replace(/\.convex\.cloud$/, ".convex.site");
      return `${url.origin}/receipts/delivered`;
    }
  } catch {
    return null;
  }
  return `${cloud}/http/receipts/delivered`;
}

/**
 * The payload fields for one recipient of one message push, or null when the
 * feature is off. Keys are a cross-language contract with
 * NotificationService.swift, CallFcmService.kt and web/mh-push-sw.js — see
 * test/push_payload_contract_test.dart.
 */
export async function receiptFields(
  roomId: string,
  userId: string,
  createdAt: string,
): Promise<Record<string, string> | null> {
  const s = secret();
  const url = receiptEndpoint();
  if (!s || !url) return null;
  const sig = await crypto.subtle.sign(
    "HMAC",
    await key(s, "sign"),
    enc.encode(message(roomId, userId, createdAt)),
  );
  return {
    rcptUrl: url,
    rcptUser: userId,
    rcptSig: toBase64Url(new Uint8Array(sig)),
  };
}

/** Whether [sig] is this deployment's signature over the three fields. */
export async function verifyReceipt(
  roomId: string,
  userId: string,
  createdAt: string,
  sig: string,
): Promise<boolean> {
  const s = secret();
  const bytes = fromBase64Url(sig);
  if (!s || !bytes) return false;
  // `verify` rather than comparing strings: it is constant-time.
  return await crypto.subtle.verify(
    "HMAC",
    await key(s, "verify"),
    bytes,
    enc.encode(message(roomId, userId, createdAt)),
  );
}

// ─────────────────────────── call ringing ───────────────────────────
//
// The same trick for an incoming call: the ring push carries a proof that
// this callee's phone has the ringer up, which the native push handlers
// (AppDelegate.swift's PushKit handler, CallFcmService.kt) post back once
// the card is actually on screen, from a process that may have no Dart and
// no session. `/calls/ringing` (http.ts) checks it and moves the call from
// the caller's "calling" to "ringing". The domain prefix keeps a ring proof
// and a delivery proof from ever being the same string.

function ringMessage(callId: string, userId: string): string {
  return `ring|${callId}|${userId}`;
}

// The device half of the proof. The ring proof says "one of this callee's
// phones"; this one says WHICH, so the answer that ends a card there can
// stand in for that device's dismissal ack (http.ts `/calls/ringing`,
// calls.ts `nativeCardEndedInternal`). Its own domain prefix: it must never
// verify as a ring proof, nor the reverse.
function ringDeviceMessage(
  callId: string,
  userId: string,
  deviceId: string,
): string {
  return `ringdev|${callId}|${userId}|${deviceId}`;
}

/** Where the phone posts a ring proof: the receipts endpoint's sibling. */
export function ringEndpoint(): string | null {
  const receipts = receiptEndpoint();
  if (!receipts || !receipts.endsWith("/receipts/delivered")) return null;
  return receipts.slice(0, -"/receipts/delivered".length) + "/calls/ringing";
}

/**
 * The ring-push fields for one callee of one call, or null when the feature
 * is off (no `RECEIPT_SECRET`). Keys are a cross-language contract with
 * AppDelegate.swift and CallFcmService.kt — see
 * test/push_payload_contract_test.dart.
 *
 * With [deviceId] — the device this push goes to — the fields also carry the
 * signed device half (`ringDevice`, `ringDeviceSig`), which the phone posts
 * back with the proof. Only the iPhone reads it: a PushKit `taken` with no
 * card left to end is a one-second phantom ring there, and the answer that
 * ends a card is the earliest honest moment to say the card is gone.
 */
export async function ringFields(
  callId: string,
  userId: string,
  deviceId?: string,
): Promise<Record<string, string> | null> {
  const s = secret();
  const url = ringEndpoint();
  if (!s || !url) return null;
  const k = await key(s, "sign");
  const sig = await crypto.subtle.sign(
    "HMAC",
    k,
    enc.encode(ringMessage(callId, userId)),
  );
  const out: Record<string, string> = {
    ringUrl: url,
    ringUser: userId,
    ringSig: toBase64Url(new Uint8Array(sig)),
  };
  if (deviceId) {
    const deviceSig = await crypto.subtle.sign(
      "HMAC",
      k,
      enc.encode(ringDeviceMessage(callId, userId, deviceId)),
    );
    out.ringDevice = deviceId;
    out.ringDeviceSig = toBase64Url(new Uint8Array(deviceSig));
  }
  return out;
}

/**
 * Whether [sig] is this deployment's device proof: that the invite push for
 * [callId] went to [deviceId] of the callee [userId].
 */
export async function verifyRingDevice(
  callId: string,
  userId: string,
  deviceId: string,
  sig: string,
): Promise<boolean> {
  const s = secret();
  const bytes = fromBase64Url(sig);
  if (!s || !bytes) return false;
  return await crypto.subtle.verify(
    "HMAC",
    await key(s, "verify"),
    bytes,
    enc.encode(ringDeviceMessage(callId, userId, deviceId)),
  );
}

/** Whether [sig] is this deployment's ring proof for the callee of [callId]. */
export async function verifyRing(
  callId: string,
  userId: string,
  sig: string,
): Promise<boolean> {
  const s = secret();
  const bytes = fromBase64Url(sig);
  if (!s || !bytes) return false;
  return await crypto.subtle.verify(
    "HMAC",
    await key(s, "verify"),
    bytes,
    enc.encode(ringMessage(callId, userId)),
  );
}

// ───────────────────── ciphertext fetch (E2EE push) ─────────────────────
//
// A ciphertext row too big for the sealed push envelope rides as `fetch: "1"`
// (docs/design/e2ee.html 10.2). The notification extension has no Convex
// session, so, as with the delivery and ring proofs above, the push carries
// its own proof: an HMAC over (message, recipient) that `/e2ee/fetch`
// (http.ts) checks before it returns one row. Own domain prefix: it never
// verifies as a delivery or ring proof, nor the reverse. The proof sits in the
// SEALED part of the push only, so the push vendor never sees it.

function fetchMessage(messageId: string, userId: string): string {
  return `e2eefetch|${messageId}|${userId}`;
}

/** Where the extension posts a fetch: the receipts endpoint's sibling. */
export function fetchEndpoint(): string | null {
  const receipts = receiptEndpoint();
  if (!receipts || !receipts.endsWith("/receipts/delivered")) return null;
  return receipts.slice(0, -"/receipts/delivered".length) + "/e2ee/fetch";
}

/**
 * The sealed-only fetch fields for one recipient of one E2EE message, or null
 * when the feature is off (no `RECEIPT_SECRET`). Keys are a cross-language
 * contract with ios/Shared/ShareGroup.swift (E2eeNse.fetchRow) and
 * E2eeNse.kt, pinned by test/push_payload_contract_test.dart.
 */
export async function e2eeFetchFields(
  messageId: string,
  userId: string,
): Promise<Record<string, string> | null> {
  const s = secret();
  const url = fetchEndpoint();
  if (!s || !url) return null;
  const sig = await crypto.subtle.sign(
    "HMAC",
    await key(s, "sign"),
    enc.encode(fetchMessage(messageId, userId)),
  );
  return {
    fetchUrl: url,
    fetchUser: userId,
    fetchSig: toBase64Url(new Uint8Array(sig)),
  };
}

/** Whether [sig] is this deployment's fetch proof for [messageId] and [userId]. */
export async function verifyE2eeFetch(
  messageId: string,
  userId: string,
  sig: string,
): Promise<boolean> {
  const s = secret();
  const bytes = fromBase64Url(sig);
  if (!s || !bytes) return false;
  return await crypto.subtle.verify(
    "HMAC",
    await key(s, "verify"),
    bytes,
    enc.encode(fetchMessage(messageId, userId)),
  );
}
