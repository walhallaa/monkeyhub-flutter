/**
 * HTTP endpoints.
 *
 * Two of them. `/receipts/delivered` is documented at its route. The first
 * exists because of a property of this
 * deployment: `ctx.storage.getUrl` here returns `<site>/api/storage/<uuid>`
 * with no signature and no expiry (lib/media/file_url_cache.dart documents
 * this and caches URLs across launches on the strength of it). A URL like that
 * is equivalent to the file itself, forever — which is fine for an avatar and
 * fatal for a photo whose whole promise is that it can be looked at once.
 *
 * So view-once bytes are never addressed by storage URL. `messages:openViewOnce`
 * mints a short-lived, single-purpose nonce, and this route trades that nonce
 * for the bytes. Scraping the request out of a browser's network tab gets you a
 * URL that stops working two minutes later.
 */

import { httpRouter } from "convex/server";
import { httpAction } from "./_generated/server";
import { internal } from "./_generated/api";
import { verifyE2eeFetch, verifyReceipt, verifyRing, verifyRingDevice } from "./receiptToken";
import { allowedAdUnits, parseSsv, verifySsv } from "./adSsv";
import { webhookAuthOk } from "./store";

const http = httpRouter();

/**
 * The web build is served from a different origin than the Convex HTTP actions
 * endpoint (see hosting/caddy-monkeyhub.conf — the app lives at
 * monkeyhub.walhallaa.com/web/), so without these headers every fetch from the
 * web client fails in the browser before it reaches us.
 */
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Access-Control-Max-Age": "86400",
};

/**
 * The Content-Type to serve a view-once blob with.
 *
 * Convex keeps whatever type the uploader's PUT declared, and on a storage
 * stream that is the only container signal a player gets (the URL has no
 * extension; see `voiceNoteContentType` in lib/screens/voice_recorder_screen.dart
 * for what that cost voice notes on iOS). So the stored type is used when it
 * belongs to the message's own family, and a family default when it is
 * missing or does not: an `audio` message is never served as `text/html`
 * from this origin just because the sender's client said so.
 *
 * The defaults are what current clients upload: `audio/mp4` for a voice
 * message, `video/mp4` for a video or video note, JPEG for a photo.
 */
export function viewOnceContentType(messageType: string, stored: string): string {
  const family =
    messageType === "audio"
      ? "audio/"
      : messageType === "video" || messageType === "videoNote"
        ? "video/"
        : messageType === "image"
          ? "image/"
          : null;
  const fallback =
    family === "audio/"
      ? "audio/mp4"
      : family === "video/"
        ? "video/mp4"
        : family === "image/"
          ? "image/jpeg"
          : "application/octet-stream";
  const type = (stored ?? "").trim().toLowerCase();
  if (family !== null && type.startsWith(family)) return type;
  return fallback;
}

http.route({
  path: "/viewOnce",
  method: "OPTIONS",
  handler: httpAction(async () => new Response(null, { status: 204, headers: corsHeaders })),
});

http.route({
  path: "/viewOnce",
  method: "GET",
  handler: httpAction(async (ctx, request) => {
    const url = new URL(request.url);
    const messageId = url.searchParams.get("m");
    const userId = url.searchParams.get("u");
    const nonce = url.searchParams.get("n");

    // One rejection shape for every failure — a bad nonce, an expired nonce,
    // someone else's nonce, and an already-burned photo are deliberately
    // indistinguishable from outside. Telling them apart would let a caller
    // probe which message ids are live view-once photos.
    const deny = () =>
      new Response("forbidden", { status: 403, headers: corsHeaders });

    if (!messageId || !userId || !nonce) return deny();

    let grant;
    try {
      grant = await ctx.runQuery(internal.messages.resolveViewOnceGrant, {
        messageId: messageId as any,
        userId: userId as any,
        nonce,
      });
    } catch (_) {
      // Malformed ids throw inside the validator rather than returning null.
      return deny();
    }
    if (!grant) return deny();

    const blob = await ctx.storage.get(grant.storageId);
    if (!blob) return deny();

    // Always the whole file, as one 200. A `Range` header is ignored rather
    // than honoured, and `Accept-Ranges: none` says so up front: a streaming
    // player handed this URL would otherwise issue a probe and then a run of
    // partial reads, each one a fresh fetch of a ticket that is meant to be
    // spent once. The contract for audio and video is the same as for a
    // photo: fetch the bytes once, into memory, and play from there.
    return new Response(blob, {
      status: 200,
      headers: {
        ...corsHeaders,
        "Content-Type": viewOnceContentType(grant.type, blob.type),
        "Accept-Ranges": "none",
        // The type above is chosen, not sniffed; keep it that way.
        "X-Content-Type-Options": "nosniff",
        // Nothing about this may be written down. A cache entry anywhere
        // between here and the decoder is a second viewing.
        "Cache-Control": "no-store, no-cache, must-revalidate, private",
        "Content-Disposition": "inline",
      },
    });
  }),
});

/**
 * A recipient's phone saying a message push arrived — the second tick, from
 * the notification extension (iOS), the push handler (Android) or the service
 * worker (web), with the app possibly not running at all. The body echoes the
 * fields the push carried; the signature over them is the whole of the
 * authentication. See receiptToken.ts.
 *
 * Answers 204 to anything well-formed whose signature checks out, whether or
 * not it moved the cursor, and 403 otherwise. The caller is a process that is
 * about to exit and will not retry either way.
 */
const receiptCors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Access-Control-Max-Age": "86400",
};

http.route({
  path: "/receipts/delivered",
  method: "OPTIONS",
  handler: httpAction(async () => new Response(null, { status: 204, headers: receiptCors })),
});

http.route({
  path: "/receipts/delivered",
  method: "POST",
  handler: httpAction(async (ctx, request) => {
    const deny = () =>
      new Response("forbidden", { status: 403, headers: receiptCors });
    let body: any;
    try {
      body = await request.json();
    } catch {
      return deny();
    }
    const { roomId, userId, createdAt, sig } = body ?? {};
    if (
      typeof roomId !== "string" ||
      typeof userId !== "string" ||
      typeof createdAt !== "string" ||
      typeof sig !== "string"
    ) {
      return deny();
    }
    const upTo = Number(createdAt);
    if (!Number.isFinite(upTo)) return deny();
    if (!(await verifyReceipt(roomId, userId, createdAt, sig))) return deny();
    try {
      await ctx.runMutation(internal.messages.markDeliveredByPush, {
        roomId: roomId as any,
        userId: userId as any,
        upTo,
      });
    } catch (e) {
      // Signed by us, so the ids were real when the push left. A room or
      // account deleted since is the only way here; nothing to tell anyone.
      console.warn(`receipts/delivered: ${(e as Error).message}`);
    }
    return new Response(null, { status: 204, headers: receiptCors });
  }),
});

/**
 * One ciphertext row for the notification extension (docs/design/e2ee.html
 * 10.2): the push's `fetch: "1"` path. The extension has no session, so the
 * sealed push carries a proof over (message, recipient) (receiptToken.ts
 * `e2eeFetchFields`). 403 for a bad proof; 404 for no readable row (gone, not a
 * member, or not ciphertext); else `{ct (base64), mlsGroupId, epoch, senderId}`.
 */
http.route({
  path: "/e2ee/fetch",
  method: "OPTIONS",
  handler: httpAction(async () => new Response(null, { status: 204, headers: receiptCors })),
});

http.route({
  path: "/e2ee/fetch",
  method: "POST",
  handler: httpAction(async (ctx, request) => {
    let body: any;
    try {
      body = await request.json();
    } catch {
      return new Response("forbidden", { status: 403, headers: receiptCors });
    }
    const { messageId, userId, sig } = body ?? {};
    if (typeof messageId !== "string" || typeof userId !== "string" || typeof sig !== "string") {
      return new Response("forbidden", { status: 403, headers: receiptCors });
    }
    if (!(await verifyE2eeFetch(messageId, userId, sig))) {
      return new Response("forbidden", { status: 403, headers: receiptCors });
    }
    try {
      const row = await ctx.runQuery(internal.e2eeSend.fetchCiphertextInternal, {
        messageId: messageId as any,
        userId: userId as any,
      });
      if (!row) return new Response("not found", { status: 404, headers: receiptCors });
      return new Response(
        JSON.stringify({
          ct: row.ct,
          mlsGroupId: row.mlsGroupId,
          epoch: row.epoch,
          senderId: row.senderId,
        }),
        { status: 200, headers: { ...receiptCors, "Content-Type": "application/json" } },
      );
    } catch (e) {
      console.warn(`e2ee/fetch: ${(e as Error).message}`);
      return new Response("not found", { status: 404, headers: receiptCors });
    }
  }),
});

/**
 * A callee's phone has the ringer up — the ring proof from the VoIP push
 * (receiptToken.ts `ringFields`), posted by AppDelegate.swift's PushKit
 * handler or CallFcmService.kt once the card is on screen. 403 for a bad
 * signature; otherwise 200 with `{status}`, the call's status ("gone" once
 * the row is GC'd, "unknown" if it could not be read), which the iPhone uses
 * to end a card raised for a call that is already over. `probe: true` reads
 * the status without reporting a ring (the iPhone's native ring watch).
 * The poster never retries.
 *
 * `deviceId` + `deviceSig` (the payload's `ringDevice`/`ringDeviceSig`) name
 * the posting phone. When the answer is one that ends the card on it, that
 * device is recorded as dismissed on the call (`calls.dismissedDeviceIds`), so
 * the grace-delayed PushKit `taken` is not sent to a phone with nothing left
 * to end. Older builds post without them and are answered as before.
 */
http.route({
  path: "/calls/ringing",
  method: "OPTIONS",
  handler: httpAction(async () => new Response(null, { status: 204, headers: receiptCors })),
});

http.route({
  path: "/calls/ringing",
  method: "POST",
  handler: httpAction(async (ctx, request) => {
    const deny = () =>
      new Response("forbidden", { status: 403, headers: receiptCors });
    let body: any;
    try {
      body = await request.json();
    } catch {
      return deny();
    }
    const { callId, userId, sig, probe, deviceId, deviceSig } = body ?? {};
    if (
      typeof callId !== "string" ||
      typeof userId !== "string" ||
      typeof sig !== "string"
    ) {
      return deny();
    }
    if (!(await verifyRing(callId, userId, sig))) return deny();
    // Which of the callee's phones is asking. Checked on its own: the ring
    // proof is the same string on every one of their devices, so it cannot
    // vouch for a device, and an unverifiable device claim records nothing.
    const device: string | null =
      typeof deviceId === "string" &&
      typeof deviceSig === "string" &&
      (await verifyRingDevice(callId, userId, deviceId, deviceSig))
        ? deviceId
        : null;
    // The call's status rides back to the phone — see
    // `calls.markRingingInternal`. "unknown" when we could not read it: the
    // phone treats only a definite terminal answer as a reason to end a card.
    let status: string = "unknown";
    try {
      const read: string | null =
        probe === true
          ? await ctx.runQuery(internal.calls.ringStatusInternal, {
              callId: callId as any,
              userId: userId as any,
            })
          : await ctx.runMutation(internal.calls.markRingingInternal, {
              callId: callId as any,
              userId: userId as any,
            });
      status = read ?? "gone";
    } catch (e) {
      console.warn(`calls/ringing: ${(e as Error).message}`);
    }
    // Anything but "ringing" ends the card on the phone (AppDelegate's
    // onRingStatus): cancelled, missed, rejected, ended, or answered on another
    // device. That answer IS this device's dismissal, recorded here so
    // `voipPush.sendVoipTaken` skips its PushKit leg. The app's own ack
    // (`calls.ackNativeDismissed`) needs a running, signed-in Flutter engine
    // and, from a process the push launched, reached the row after the 3 s
    // grace — so the push went out, found no card, and PushKit's
    // report-every-push rule rang a one-second phantom "Call": the second,
    // "stale" ring a callee saw after every cancel on a backgrounded iPhone
    // (2026-11-08). "gone" has no row to mark and no push left to skip;
    // "unknown" decided nothing, so the phone keeps its card.
    if (
      device &&
      status !== "ringing" &&
      status !== "unknown" &&
      status !== "gone"
    ) {
      try {
        await ctx.runMutation(internal.calls.nativeCardEndedInternal, {
          callId: callId as any,
          deviceId: device,
        });
      } catch (e) {
        console.warn(
          `calls/ringing: dismissal for ${device}: ${(e as Error).message}`,
        );
      }
    }
    return new Response(JSON.stringify({ status }), {
      status: 200,
      headers: { ...receiptCors, "Content-Type": "application/json" },
    });
  }),
});

/**
 * AdMob rewarded-ad server-side verification: one banana per verified ad
 * (`adSsv.ts`, `lifelines.creditAd`). Answers 200 to anything Google signed,
 * credited or not (a duplicate, an over-cap ad, a foreign ad unit, AdMob's
 * own "verify URL" test), so Google never retries a call we chose to ignore;
 * 403 to anything unsigned.
 */
http.route({
  path: "/admob/ssv",
  method: "GET",
  handler: httpAction(async (ctx, request) => {
    const p = parseSsv(new URL(request.url).search);
    if (!p) return new Response("bad request", { status: 400 });
    let ok = false;
    try {
      ok = await verifySsv(p);
    } catch (e) {
      console.warn(`admob/ssv: verify failed: ${(e as Error).message}`);
      return new Response("unavailable", { status: 503 });
    }
    if (!ok) return new Response("forbidden", { status: 403 });
    if (!allowedAdUnits().has(p.adUnit) || !p.userId || !p.transactionId) {
      return new Response("ok");
    }
    try {
      await ctx.runMutation(internal.lifelines.creditAd, {
        userId: p.userId as any,
        txId: p.transactionId,
      });
    } catch (e) {
      // A user id that is not ours (AdMob's test call) lands here.
      console.warn(`admob/ssv: credit refused: ${(e as Error).message}`);
    }
    return new Response("ok");
  }),
});

/**
 * RevenueCat webhook: a banana pack bought (credit, first pack doubled) or
 * refunded (debit). `Authorization` must equal env REVENUECAT_WEBHOOK_AUTH
 * (`store.ts`). 401 for a bad header; 200 for everything else, handled or
 * ignored, so RevenueCat never retries forever (500 only on a database
 * failure, which RevenueCat should retry).
 */
http.route({
  path: "/revenuecat",
  method: "POST",
  handler: httpAction(async (ctx, request) => {
    if (!webhookAuthOk(request.headers.get("Authorization"))) {
      return new Response("unauthorized", { status: 401 });
    }
    let event: any;
    try {
      event = ((await request.json()) as any)?.event;
    } catch {
      return new Response("ok");
    }
    const type = String(event?.type ?? "");
    const kind =
      type === "NON_RENEWING_PURCHASE" || type === "INITIAL_PURCHASE"
        ? "credit"
        : type === "CANCELLATION" || type === "REFUND"
          ? "refund"
          : null;
    if (kind && event?.app_user_id && event?.product_id && event?.transaction_id) {
      try {
        await ctx.runMutation(internal.store.apply, {
          kind,
          appUserId: String(event.app_user_id),
          productId: String(event.product_id),
          transactionId: String(event.transaction_id),
        });
      } catch (e) {
        // Transient (not an ignorable event): let RevenueCat retry.
        console.warn(`revenuecat: ${type} failed: ${(e as Error).message}`);
        return new Response("retry", { status: 500 });
      }
    }
    return new Response("ok");
  }),
});

export default http;
