// Sealed push envelope, wire format v1. NORMATIVE spec: docs/design/e2ee.html
// section 10.1b. Apple and Google carry the ciphertext; only the device's own
// push key (generated on the device, registered as `userDevices.pushKey`) opens
// it.
//
// Pure: no ctx, no env, no imports. Runs in the default Convex V8 runtime and
// in Node (vitest) alike, because it only needs `crypto.subtle`, `TextEncoder`
// and `btoa`. All three transports (alert APNs, PushKit, FCM) call into this
// from the transport chokepoints in push.ts / voipPush.ts, so a new push kind
// cannot skip the seal.
//
// Outer payloads carry NOTHING but the keys listed in the spec: no names, no
// ids, no content. Pinned by pushSeal.test.ts.

export const SEAL_AAD = "mh-push-v1";
/** Longest `e` (base64 characters) we send. */
export const SEAL_MAX_E = 3000;
/** The title a sealed alert shows if the device cannot open the envelope. */
export const SEALED_TITLE = "MonkeyHub";

const enc = new TextEncoder();

// ───────────── base64 helpers ─────────────

export function b64(bytes: Uint8Array): string {
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(s);
}

function hex(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += b.toString(16).padStart(2, "0");
  return s;
}

/**
 * [s] as the 32 key bytes, or null. Accepts base64url with or without padding
 * and nothing else: anything that does not decode to exactly 32 bytes is not a
 * push key and is ignored at registration.
 */
export function decodePushKey(s: unknown): Uint8Array | null {
  if (typeof s !== "string" || s.length < 43 || s.length > 44) return null;
  if (!/^[A-Za-z0-9_-]+={0,1}$/.test(s)) return null;
  const std = s.replace(/-/g, "+").replace(/_/g, "/").replace(/=+$/, "");
  let bin: string;
  try {
    bin = atob(std + "=".repeat((4 - (std.length % 4)) % 4));
  } catch {
    return null;
  }
  if (bin.length !== 32) return null;
  const out = new Uint8Array(32);
  for (let i = 0; i < 32; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/** The canonical (unpadded base64url) form of a valid key, else undefined. */
export function normalizePushKey(s: unknown): string | undefined {
  const k = decodePushKey(s);
  if (!k) return undefined;
  return b64(k).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

// ───────────── primitives ─────────────

// Imported per call: a CryptoKey is cheap to make and a push action seals a
// handful of payloads, so a cache would be complexity for nothing.
async function aesKey(key: Uint8Array): Promise<CryptoKey> {
  return crypto.subtle.importKey("raw", key as BufferSource, "AES-GCM", false, ["encrypt"]);
}

/** hex(HMAC-SHA256(key, label + ":" + value))[0:chars] */
export async function hmacHex(
  key: Uint8Array,
  label: "thread" | "collapse",
  value: string,
  chars: number,
): Promise<string> {
  const k = await crypto.subtle.importKey(
    "raw",
    key as BufferSource,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", k, enc.encode(`${label}:${value}`)));
  return hex(mac).slice(0, chars);
}

export type SealInner = {
  v: 1;
  t?: string;
  s?: string;
  b?: string;
  d: Record<string, unknown>;
};

// base64 length of nonce(12) + plaintext(n) + tag(16)
function sealedLength(n: number): number {
  return Math.ceil((12 + n + 16) / 3) * 4;
}

function codePoints(s: string): string[] {
  return Array.from(s);
}

/**
 * [inner] cut down until its envelope fits in [SEAL_MAX_E]: `b` and `d.content`
 * lose characters first (the longer one each round), then `s` and `t`.
 * Exported for the test.
 */
export function fitInner(inner: SealInner, maxE = SEAL_MAX_E): SealInner {
  const cur: SealInner = { ...inner, d: { ...inner.d } };
  const size = () => enc.encode(JSON.stringify(cur)).length;
  const fits = () => sealedLength(size()) <= maxE;
  if (fits()) return cur;
  // An E2EE message's ciphertext (`d.ct`) never gets truncated: half an MLS
  // message is useless. If it does not fit it is dropped whole and `d.fetch`
  // tells the extension to fetch the row instead (docs/design/e2ee.html 10.2).
  if (typeof cur.d.ct === "string") {
    delete cur.d.ct;
    cur.d.fetch = "1";
    if (fits()) return cur;
  }
  const maxBytes = (Math.floor(maxE / 4) * 3) - 28;
  const b = typeof cur.b === "string" ? cur.b : undefined;
  const c = typeof cur.d.content === "string" ? (cur.d.content as string) : undefined;
  // JSON-encoded byte length of one code point (escaping included).
  const cpBytes = (cp: string) => enc.encode(JSON.stringify(cp)).length - 2;
  const jsonBytes = (s: string) => enc.encode(JSON.stringify(s)).length - 2;
  // Longest prefix of [s] whose JSON encoding fits in [n] bytes.
  const prefix = (s: string, n: number) => {
    let out = "";
    let used = 0;
    for (const cp of codePoints(s)) {
      const l = cpBytes(cp);
      if (used + l > n) break;
      out += cp;
      used += l;
    }
    return out;
  };
  if (b !== undefined) cur.b = "";
  if (c !== undefined) cur.d.content = "";
  // Shared budget for the two texts, split fairly: a short one keeps all of
  // itself and the long one gets the rest.
  const avail = Math.max(0, maxBytes - size());
  const bNeed = b === undefined ? 0 : jsonBytes(b);
  const cNeed = c === undefined ? 0 : jsonBytes(c);
  let bBudget: number;
  let cBudget: number;
  if (b === undefined) { bBudget = 0; cBudget = avail; }
  else if (c === undefined) { bBudget = avail; cBudget = 0; }
  else {
    const half = Math.floor(avail / 2);
    if (bNeed <= half) { bBudget = bNeed; cBudget = avail - bNeed; }
    else if (cNeed <= half) { cBudget = cNeed; bBudget = avail - cNeed; }
    else { bBudget = half; cBudget = avail - half; }
  }
  if (b !== undefined) cur.b = prefix(b, bBudget);
  if (c !== undefined) cur.d.content = prefix(c, cBudget);
  if (!fits()) delete cur.s;
  if (!fits()) delete cur.t;
  return cur;
}

/** `e` for [inner] under [key]: base64(nonce || ciphertext || tag). */
export async function sealInner(key: Uint8Array, inner: SealInner): Promise<string> {
  const fitted = fitInner(inner);
  const nonce = crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv: nonce, additionalData: enc.encode(SEAL_AAD), tagLength: 128 },
      await aesKey(key),
      enc.encode(JSON.stringify(fitted)),
    ),
  );
  const out = new Uint8Array(nonce.length + ct.length);
  out.set(nonce, 0);
  out.set(ct, nonce.length);
  return b64(out);
}

// ───────────── per transport ─────────────

type Loose = Record<string, unknown>;

/**
 * Seals an APNs alert/background body built by `buildApnsBody`.
 *
 * Inner: title/subtitle/body from `aps.alert`, `d` = every custom key of the
 * plain body plus `threadId` and `collapseId` (the real values the NSE needs to
 * restore, since the outer ones are HMACs). Outer: `aps` with the localized
 * fallback alert, `mutable-content: 1`, opaque `thread-id`, and the
 * badge/sound/category/interruption-level that were there already; plus `e`.
 */
export async function sealApnsBody(
  plain: Loose,
  key: Uint8Array,
  opts: { fallbackBody: string; threadId?: string; collapseId?: string },
): Promise<{ body: Loose; collapseHeader?: string }> {
  const { aps: plainAps, ...custom } = plain as { aps: Loose } & Loose;
  const alert = plainAps.alert as Record<string, string> | undefined;
  const d: Record<string, unknown> = { ...custom };
  if (opts.threadId) d.threadId = opts.threadId;
  if (opts.collapseId) d.collapseId = opts.collapseId;
  const inner: SealInner = { v: 1, d };
  if (alert) {
    inner.t = alert.title;
    if (alert.subtitle) inner.s = alert.subtitle;
    inner.b = alert.body;
  }
  const aps: Loose = {};
  for (const [k, val] of Object.entries(plainAps)) {
    if (k === "alert" || k === "thread-id" || k === "mutable-content") continue;
    aps[k] = val;
  }
  if (alert) {
    aps.alert = { title: SEALED_TITLE, body: opts.fallbackBody };
    aps["mutable-content"] = 1;
    if (opts.threadId) aps["thread-id"] = await hmacHex(key, "thread", opts.threadId, 16);
  }
  return {
    body: { aps, e: await sealInner(key, inner) },
    collapseHeader: opts.collapseId
      ? await hmacHex(key, "collapse", opts.collapseId, 32)
      : undefined,
  };
}

/**
 * FCM: `data` = `{e}`, plus the content-free `q: "1"` for a SILENT kind (dismiss
 * and any data-only push that must never show a banner), so the Android service
 * can stay quiet if it cannot open the envelope. `data` is the flat string map
 * sent today, unchanged inside.
 */
export async function sealFcmData(
  data: Record<string, string>,
  key: Uint8Array,
  silent = false,
): Promise<{ e: string; q?: string }> {
  const inner: SealInner = { v: 1, d: { ...data } };
  if (data.title) inner.t = data.title;
  if (data.body) inner.b = data.body;
  const e = await sealInner(key, inner);
  return silent ? { e, q: "1" } : { e };
}

/** PushKit / call FCM: the call payload is the whole inner `d`. */
export async function sealVoipPayload(
  payload: Loose,
  key: Uint8Array,
  collapseId: string | undefined,
): Promise<{ body: { e: string }; collapse?: string }> {
  return {
    body: { e: await sealInner(key, { v: 1, d: payload }) },
    collapse: collapseId ? await hmacHex(key, "collapse", collapseId, 32) : undefined,
  };
}
