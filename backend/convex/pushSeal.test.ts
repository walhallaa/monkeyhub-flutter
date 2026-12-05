import { describe, expect, it } from "vitest";
import {
  SEAL_AAD,
  SEAL_MAX_E,
  decodePushKey,
  normalizePushKey,
  sealApnsBody,
} from "./pushSeal";
import {
  apnsWireFor,
  fcmWireFor,
  sealedFallbackFor,
  secretPreviewFor,
  type AlertKind,
  type AlertSpec,
} from "./push";
import { voipApnsWire, voipFcmWire } from "./voipPush";

// Independent implementation of the spec on Web Crypto (no node types in the
// Convex tsconfig), deliberately not sharing code with pushSeal.ts.
const randomBytes = (n: number) => crypto.getRandomValues(new Uint8Array(n));
const b64 = (u: Uint8Array) => btoa(String.fromCharCode(...u));
const b64url = (u: Uint8Array) => b64(u).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const unb64 = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
const keyBytes = randomBytes(32);
const key = b64url(keyBytes);

/** AES-256-GCM open of `e` under [k] with [aad]; throws on any mismatch. */
async function openRaw(e: string, k: Uint8Array, aad: string): Promise<string> {
  const raw = unb64(e);
  expect(e).toBe(b64(raw)); // standard alphabet, padded
  const nonce = raw.subarray(0, 12);
  expect(nonce.length).toBe(12);
  const ck = await crypto.subtle.importKey("raw", k as BufferSource, "AES-GCM", false, ["decrypt"]);
  const pt = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: nonce as BufferSource, additionalData: new TextEncoder().encode(aad), tagLength: 128 },
    ck,
    raw.subarray(12) as BufferSource,
  );
  return new TextDecoder().decode(pt);
}

async function open(e: string, k = keyBytes): Promise<any> {
  return JSON.parse(await openRaw(e, k, SEAL_AAD));
}

async function hm(label: string, v: string, n: number): Promise<string> {
  const k = await crypto.subtle.importKey("raw", keyBytes as BufferSource, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`${label}:${v}`)));
  return Array.from(mac, (x) => x.toString(16).padStart(2, "0")).join("").slice(0, n);
}

const spec = (over: Partial<AlertSpec> = {}): AlertSpec => ({
  kind: "message",
  title: "Alice",
  subtitle: "Book club",
  body: "see you at 8",
  data: { roomId: "room123", content: "see you at 8", senderName: "Alice", createdAt: "5" },
  badge: 3,
  threadId: "room123",
  collapseId: "msg456",
  ...over,
});

const OUTER_APS_ALLOWED = new Set([
  "alert", "mutable-content", "thread-id", "badge", "sound", "category",
  "interruption-level", "content-available",
]);

function expectOpaque(json: unknown, secrets: string[]) {
  const s = JSON.stringify(json);
  for (const x of secrets) expect(s).not.toContain(x);
}

describe("push key validation", () => {
  it("accepts exactly 32 bytes of base64url", () => {
    expect(decodePushKey(key)).toHaveLength(32);
    expect(normalizePushKey(key + "=")).toBe(key);
    expect(decodePushKey(b64url(randomBytes(31)))).toBeNull();
    expect(decodePushKey(b64url(randomBytes(33)))).toBeNull();
    expect(decodePushKey("not a key!")).toBeNull();
    expect(decodePushKey(undefined)).toBeNull();
    expect(decodePushKey(b64(randomBytes(32)))).toSatisfy(
      (x: unknown) => x === null || (x as Uint8Array).length === 32,
    );
  });
});

describe("APNs alert seal", () => {
  it("round-trips and keeps the outer payload opaque", async () => {
    const w = await apnsWireFor(spec(), { pushKey: key, locale: "tr" });
    const body = w.body as any;
    expect(Object.keys(body).sort()).toEqual(["aps", "e"]);
    for (const k of Object.keys(body.aps)) expect(OUTER_APS_ALLOWED.has(k)).toBe(true);
    expect(body.aps.alert).toEqual({ title: "MonkeyHub", body: "Yeni mesaj" });
    expect(body.aps["mutable-content"]).toBe(1);
    expect(body.aps["thread-id"]).toBe(await hm("thread", "room123", 16));
    expect(body.aps.category).toBe("CHAT_MESSAGE");
    expect(body.aps.badge).toBe(3);
    expect(w.collapseId).toBe(await hm("collapse", "msg456", 32));
    expectOpaque(body, ["Alice", "Book club", "see you", "room123", "msg456"]);
    const inner = await open(body.e);
    expect(inner).toMatchObject({
      v: 1, t: "Alice", s: "Book club", b: "see you at 8",
      d: { roomId: "room123", content: "see you at 8", threadId: "room123", collapseId: "msg456" },
    });
  });

  it("seals every kind, including dismiss", async () => {
    const kinds: AlertKind[] = [
      "message", "approval", "call_invite", "group_call_invite", "dismiss",
      "daily_games", "friend_moment", "game_result", "huddle",
    ];
    for (const kind of kinds) {
      const w = await apnsWireFor(spec({ kind }), { pushKey: key });
      const body = w.body as any;
      expect(Object.keys(body).sort()).toEqual(["aps", "e"]);
      for (const k of Object.keys(body.aps)) expect(OUTER_APS_ALLOWED.has(k)).toBe(true);
      expectOpaque(body, ["Alice", "room123", "msg456", "see you"]);
      expect((await open(body.e)).v).toBe(1);
      if (kind === "dismiss") {
        expect(body.aps.alert).toBeUndefined();
        expect(body.aps["content-available"]).toBe(1);
      }
    }
  });

  it("gives a device without a key exactly today's payload", async () => {
    const s = spec();
    for (const d of [{}, { pushKey: "garbage" }, { pushKey: undefined }]) {
      const w = await apnsWireFor(s, d);
      expect(w.collapseId).toBe("msg456");
      expect(w.body.e).toBeUndefined();
      expect((w.body as any).aps.alert.title).toBe("Alice");
      expect((w.body as any).roomId).toBe("room123");
    }
    const f = (await fcmWireFor(s, "tok", {})) as any;
    expect(f.data.roomId).toBe("room123");
    expect(f.data.e).toBeUndefined();
    const v = await voipApnsWire({ kind: "invite", callId: "c1" }, undefined);
    expect(v).toEqual({ body: { kind: "invite", callId: "c1" }, collapseId: "c1" });
    const vf = await voipFcmWire({ kind: "invite", callId: "c1" }, undefined);
    expect(vf).toEqual({ data: { kind: "invite", callId: "c1" }, collapseKey: "c1" });
  });

  it("truncates b and d.content to fit the cap, nothing else", async () => {
    const huge = "é".repeat(5000) + "😀".repeat(500);
    const s = spec({ body: huge, data: { roomId: "r", content: huge, mention: "true" } });
    const raw = await sealApnsBody(
      { aps: { alert: { title: "t", body: huge } }, roomId: "r", content: huge, mention: "true" },
      keyBytes,
      { fallbackBody: "x" },
    );
    expect((raw.body.e as string).length).toBeLessThanOrEqual(SEAL_MAX_E);
    const inner = await open(raw.body.e as string);
    expect(inner.d.mention).toBe("true");
    expect(inner.d.roomId).toBe("r");
    expect(inner.b.length).toBeGreaterThan(0);
    expect(huge.startsWith(inner.b)).toBe(true);
    expect(huge.startsWith(inner.d.content)).toBe(true);
    expect(inner.b.length).toBeLessThan(huge.length);
    const w = await apnsWireFor(s, { pushKey: key });
    expect(((w.body as any).e as string).length).toBeLessThanOrEqual(SEAL_MAX_E);
  });

  it("uses a fresh 12-byte nonce each time and rejects a wrong AAD or key", async () => {
    const a = ((await apnsWireFor(spec(), { pushKey: key })).body as any).e as string;
    const b = ((await apnsWireFor(spec(), { pushKey: key })).body as any).e as string;
    expect(unb64(a).subarray(0, 12)).not.toEqual(unb64(b).subarray(0, 12));
    await expect(open(a, randomBytes(32))).rejects.toThrow();
    await expect(openRaw(a, keyBytes, "wrong")).rejects.toThrow();
  });
});

describe("FCM seal", () => {
  it("data is {e} only; priority/ttl unchanged; inner is today's flat map", async () => {
    const plain = (await fcmWireFor(spec(), "tok", {})) as any;
    const m = (await fcmWireFor(spec(), "tok", { pushKey: key })) as any;
    expect(Object.keys(m.data)).toEqual(["e"]);
    expect(m.android).toEqual(plain.android);
    expect(m.token).toBe("tok");
    expectOpaque(m, ["Alice", "room123", "msg456", "see you"]);
    const dis = (await fcmWireFor(spec({ kind: "dismiss" }), "tok", { pushKey: key })) as any;
    expect(Object.keys(dis.data).sort()).toEqual(["e", "q"]);
    expect(dis.data.q).toBe("1");
    for (const kind of ["message", "approval", "call_invite", "huddle", "daily_games"] as AlertKind[]) {
      const x = (await fcmWireFor(spec({ kind }), "tok", { pushKey: key })) as any;
      expect(Object.keys(x.data)).toEqual(["e"]);
    }
    const inner = await open(m.data.e);
    expect(inner.t).toBe("Alice");
    expect(inner.b).toBe("see you at 8");
    expect(inner.d).toEqual(plain.data);
  });
});

describe("VoIP seal", () => {
  const payload = { kind: "invite", callId: "call789", callerName: "Alice", roomId: "room1" };

  it("PushKit body is {e} only with an HMAC collapse id", async () => {
    const w = await voipApnsWire(payload, key);
    expect(Object.keys(w.body)).toEqual(["e"]);
    expect(w.collapseId).toBe(await hm("collapse", "call789", 32));
    expectOpaque(w, ["Alice", "call789", "room1"]);
    expect(await open(w.body.e as string)).toEqual({ v: 1, d: payload });
  });

  it("FCM call data is {e} only with an HMAC collapse_key", async () => {
    const w = await voipFcmWire(payload, key);
    expect(Object.keys(w.data)).toEqual(["e"]);
    expect(w.collapseKey).toBe(await hm("collapse", "call789", 32));
    expectOpaque(w, ["Alice", "call789"]);
    expect((await open(w.data.e)).d).toEqual(payload);
  });

  it("group calls collapse on groupCallId", async () => {
    const w = await voipApnsWire({ kind: "group_taken", groupCallId: "g1" }, key);
    expect(w.collapseId).toBe(await hm("collapse", "g1", 32));
  });
});

describe("sealedFallbackFor", () => {
  const locales = ["en", "tr", "es", "fr", "pt", "pt-BR", "sv", "ar", "hi", "ja", "ko", "zh"];
  it("covers every locale secretPreviewFor does, without em dashes", () => {
    for (const l of locales) {
      expect(sealedFallbackFor(l, "message")).not.toBe(sealedFallbackFor(l, "huddle"));
      expect(sealedFallbackFor(l, "message")).not.toContain("—");
      expect(sealedFallbackFor(l, "approval")).not.toContain("—");
      expect(secretPreviewFor(l)).toBeTruthy();
    }
    expect(sealedFallbackFor(undefined, "message")).toBe("New message");
    expect(sealedFallbackFor("xx", "dismiss")).toBe("New notification");
    expect(sealedFallbackFor("pt_PT", "message")).toBe("Nova mensagem");
  });
});
