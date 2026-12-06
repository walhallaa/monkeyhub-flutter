import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { api } from "./_generated/api";
import { E2EE_ERR } from "./e2ee";
import { all, bytes, enroll, get, signUp } from "./e2eeTestUtils";
import schema from "./schema";

/**
 * Recovery and device link (docs/design/e2ee.html 8.2, 14): phrase-wrapped ASK
 * blobs, "reset encryption", and the sealed transfer riding the QR login row.
 * convex-test, no crypto: the server only relays opaque bytes.
 */

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(Date.UTC(2026, 11, 6, 12, 0, 0));
});
afterEach(() => {
  vi.useRealTimers();
});

const fails = async (p: Promise<any>, code: string) => {
  await expect(p).rejects.toThrow(code);
};

describe("setPhraseBackup", () => {
  test("stores the blobs when the phrase hash matches, and myAccount returns them", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    await enroll(t, alice);
    const r = await t.mutation(api.e2ee.setPhraseBackup, {
      sessionToken: alice.token,
      recoveryKeyHash: "recovery-alice",
      wrappedAsk: bytes(60, 4),
      wrappedAk: bytes(60, 5),
    });
    expect(r).toBeNull();
    const mine: any = await t.query(api.e2ee.myAccount, { sessionToken: alice.token });
    expect(new Uint8Array(mine.phraseWrappedAsk)[0]).toBe(4);
    expect(new Uint8Array(mine.phraseWrappedAk)[0]).toBe(5);
  });

  test("a wrong hash is a refusal that counts, and enough of them lock it", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    await enroll(t, alice);
    const args = { sessionToken: alice.token, wrappedAsk: bytes(60) };
    for (let i = 0; i < 5; i++) {
      expect(await t.mutation(api.e2ee.setPhraseBackup, { ...args, recoveryKeyHash: `guess-${i}` })).toEqual({
        __refused: E2EE_ERR.badPhrase,
      });
    }
    await fails(
      t.mutation(api.e2ee.setPhraseBackup, { ...args, recoveryKeyHash: "recovery-alice" }),
      "TOO_MANY_ATTEMPTS",
    );
    const mine: any = await t.query(api.e2ee.myAccount, { sessionToken: alice.token });
    expect(mine.phraseWrappedAsk).toBeNull();
  });

  test("needs an E2EE account and caps the blob", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const args = { sessionToken: alice.token, recoveryKeyHash: "recovery-alice", wrappedAsk: bytes(60) };
    await fails(t.mutation(api.e2ee.setPhraseBackup, args), E2EE_ERR.noAccount);
    await enroll(t, alice);
    await fails(t.mutation(api.e2ee.setPhraseBackup, { ...args, wrappedAsk: bytes(5000) }), E2EE_ERR.tooBig);
    await fails(t.mutation(api.e2ee.setPhraseBackup, { ...args, wrappedAsk: bytes(0) }), E2EE_ERR.tooBig);
  });

  test("rotating the phrase drops the old blobs (a spent phrase must not guard the ASK)", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    await enroll(t, alice);
    await t.mutation(api.e2ee.setPhraseBackup, {
      sessionToken: alice.token,
      recoveryKeyHash: "recovery-alice",
      wrappedAsk: bytes(60),
    });
    await t.mutation(api.auth.setRecoveryKey as any, {
      sessionToken: alice.token,
      userId: alice.userId,
      passwordHash: "hash-alice",
      recoveryKeyHash: "recovery-alice-2",
    });
    const mine: any = await t.query(api.e2ee.myAccount, { sessionToken: alice.token });
    expect(mine.phraseWrappedAsk).toBeNull();
    // The holder re-wraps under the new phrase.
    await t.mutation(api.e2ee.setPhraseBackup, {
      sessionToken: alice.token,
      recoveryKeyHash: "recovery-alice-2",
      wrappedAsk: bytes(60, 8),
    });
    const again: any = await t.query(api.e2ee.myAccount, { sessionToken: alice.token });
    expect(new Uint8Array(again.phraseWrappedAsk)[0]).toBe(8);
  });
});

describe("resetAccount", () => {
  test("new key, version bump, blobs dropped, every live device revoked, resetAt stamped", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const dev = await enroll(t, alice);
    await t.mutation(api.e2ee.setPhraseBackup, {
      sessionToken: alice.token,
      recoveryKeyHash: "recovery-alice",
      wrappedAsk: bytes(60),
    });
    const r = await t.mutation(api.e2ee.resetAccount, { sessionToken: alice.token, askPublic: bytes(32, 77) });
    expect(r).toEqual({ askVersion: 2 });
    const [acct] = await all(t, "e2eeAccounts");
    expect(new Uint8Array(acct.askPublic)[0]).toBe(77);
    expect(acct.askVersion).toBe(2);
    expect(acct.resetAt).toBe(Date.now());
    expect(acct.phraseWrappedAsk).toBeUndefined();
    const d = await get(t, dev);
    expect(d.revokedAt).toBeDefined();
    expect(d.revokedReason).toBe("ask_reset");
    // The install registers again under the new key.
    const again = await t.mutation(api.e2ee.registerDevice, {
      sessionToken: alice.token,
      deviceId: alice.deviceId,
      sigPublic: bytes(32, 3),
      hpkePublic: bytes(32, 7),
      credential: bytes(64, 9),
      platform: "ios",
      keyPackages: [{ kp: bytes(300, 1) }],
    });
    expect(again.created).toBe(true);
  });

  test("needs an account; never touches another user's", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const bob = await signUp(t, "bob");
    await fails(t.mutation(api.e2ee.resetAccount, { sessionToken: alice.token, askPublic: bytes(32) }), E2EE_ERR.noAccount);
    await enroll(t, bob);
    await fails(t.mutation(api.e2ee.resetAccount, { sessionToken: alice.token, askPublic: bytes(32) }), E2EE_ERR.noAccount);
    const [acct] = await all(t, "e2eeAccounts");
    expect(acct.askVersion).toBe(1);
  });
});

describe("device link over the QR row", () => {
  const link = async (t: any, p: { token: string }) =>
    (await t.mutation(api.deviceLogin.createLinkRequest, {
      sessionToken: p.token,
      deviceInfo: "Pixel",
      newDeviceHpkePublic: bytes(32, 2),
      newDeviceNonce: bytes(32, 3),
    })) as { requestId: string; expiresAt: number };

  test("approve with a sealed blob; only the approving user reads it; finish deletes it", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const phone = await signUp(t, "mallory");
    const { requestId } = await link(t, alice);

    const pending: any = await t.query(api.deviceLogin.getLinkTransfer, { sessionToken: alice.token, requestId });
    expect(pending).toEqual({ status: "pending", sealedTransfer: null });

    await t.mutation(api.deviceLogin.respondToDeviceLoginRequest, {
      sessionToken: alice.token,
      callerId: alice.userId,
      approve: true,
      requestId,
      sealedTransfer: bytes(200, 6),
    });
    const got: any = await t.query(api.deviceLogin.getLinkTransfer, { sessionToken: alice.token, requestId });
    expect(got.status).toBe("approved");
    expect(got.sealedTransfer.byteLength).toBe(200);

    // A different account holding the id sees nothing.
    const other: any = await t.query(api.deviceLogin.getLinkTransfer, { sessionToken: phone.token, requestId });
    expect(other).toEqual({ status: "invalid", sealedTransfer: null });

    await fails(
      t.mutation(api.deviceLogin.finishLinkRequest, { sessionToken: phone.token, requestId }),
      "DEVICE_LOGIN_REQUEST_INVALID",
    );
    await t.mutation(api.deviceLogin.finishLinkRequest, { sessionToken: alice.token, requestId });
    const [row] = await all(t, "deviceLoginRequests");
    expect(row.status).toBe("consumed");
    expect(row.sealedTransfer).toBeUndefined();
  });

  test("a link row can never be exchanged for a session", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const { requestId } = await link(t, alice);
    await t.mutation(api.deviceLogin.respondToDeviceLoginRequest, {
      sessionToken: alice.token,
      callerId: alice.userId,
      approve: true,
      requestId,
    });
    await fails(
      t.mutation(api.deviceLogin.exchangeDeviceLoginRequest, { requestId, deviceId: "thief" }),
      "DEVICE_LOGIN_REQUEST_INVALID",
    );
  });

  test("a sealed blob needs a key on the row, an approval, and a size under the cap", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    // A signed-out QR login that sent no key cannot receive a transfer.
    const plain: any = await t.mutation(api.deviceLogin.createLoginRequest, { deviceInfo: "Chrome" });
    await fails(
      t.mutation(api.deviceLogin.respondToDeviceLoginRequest, {
        sessionToken: alice.token,
      callerId: alice.userId,
        approve: true,
        requestId: plain.requestId,
        sealedTransfer: bytes(50),
      }),
      "DEVICE_LOGIN_REQUEST_INVALID",
    );
    const { requestId } = await link(t, alice);
    await fails(
      t.mutation(api.deviceLogin.respondToDeviceLoginRequest, {
        sessionToken: alice.token,
      callerId: alice.userId,
        approve: false,
        requestId,
        sealedTransfer: bytes(50),
      }),
      "DEVICE_LOGIN_REQUEST_INVALID",
    );
    await fails(
      t.mutation(api.deviceLogin.respondToDeviceLoginRequest, {
        sessionToken: alice.token,
      callerId: alice.userId,
        approve: true,
        requestId,
        sealedTransfer: bytes(5000),
      }),
      "DEVICE_LINK_TOO_LARGE",
    );
  });

  test("a signed-out QR login carries the transfer out with the session, once", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    const req: any = await t.mutation(api.deviceLogin.createLoginRequest, {
      deviceInfo: "Mac",
      newDeviceHpkePublic: bytes(32, 2),
      newDeviceNonce: bytes(32, 3),
    });
    await t.mutation(api.deviceLogin.respondToDeviceLoginRequest, {
      sessionToken: alice.token,
      callerId: alice.userId,
      approve: true,
      requestId: req.requestId,
      sealedTransfer: bytes(120, 9),
    });
    const res: any = await t.mutation(api.deviceLogin.exchangeDeviceLoginRequest, {
      requestId: req.requestId,
      deviceId: "mac-1",
    });
    expect(res.sealedTransfer.byteLength).toBe(120);
    const [row] = await all(t, "deviceLoginRequests");
    expect(row.sealedTransfer).toBeUndefined();
  });

  test("a key without a nonce (or the reverse) is refused; link requests are throttled", async () => {
    const t = convexTest(schema);
    const alice = await signUp(t, "alice");
    await fails(
      t.mutation(api.deviceLogin.createLoginRequest, { deviceInfo: "x", newDeviceHpkePublic: bytes(32) }),
      "DEVICE_LINK_BAD_KEY",
    );
    for (let i = 0; i < 20; i++) await link(t, alice);
    await fails(link(t, alice), "RATE_LIMITED");
  });
});
