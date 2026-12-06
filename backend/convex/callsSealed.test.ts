import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { api } from "./_generated/api";
import schema from "./schema";
import { enroll, signUp } from "./e2eeTestUtils";

// `initiate` schedules VoIP work on real timers; fake ones keep the suite quick.
beforeEach(() => {
  vi.useFakeTimers();
});
afterEach(() => {
  vi.useRealTimers();
});

async function setup() {
  const t = convexTest(schema);
  const caller = await signUp(t, "caller");
  const callee = await signUp(t, "callee");
  const room = await t.mutation(api.rooms.create, {
    sessionToken: caller.token,
    userId: caller.userId as any,
    name: "room",
    isPrivate: false,
  });
  await t.mutation(api.rooms.join, {
    sessionToken: callee.token,
    userId: callee.userId as any,
    roomId: room,
  });
  const callId = await t.mutation(api.calls.initiate, {
    sessionToken: caller.token,
    callerId: caller.userId as any,
    calleeId: callee.userId as any,
    roomId: room,
    type: "audio",
    callerDeviceId: caller.deviceId,
  });
  return { t, caller, callee, callId };
}

const registerDevice = (t: any, userId: any, deviceId: string) =>
  t.run((ctx: any) => ctx.db.insert("userDevices", { userId, deviceId, platform: "ios", lastSeenAt: Date.now(), createdAt: Date.now() }));

const send = (t: any, who: any, to: any, callId: any, extra: Record<string, unknown>) =>
  t.mutation(api.calls.sendSignal, {
    sessionToken: who.token,
    callId,
    fromUserId: who.userId,
    toUserId: to.userId,
    kind: "offer",
    payload: "{}",
    ...extra,
  });

describe("sealed call signals", () => {
  test("a sealed row stores opaque bytes and signalsForUser relays them; plaintext rows keep their shape", async () => {
    const { t, caller, callee, callId } = await setup();
    await send(t, caller, callee, callId, { sealed: "QUJD", targetDeviceId: callee.deviceId, fromDeviceId: caller.deviceId });
    await send(t, caller, callee, callId, { kind: "ice", payload: '{"c":1}' });
    const rows = await t.query(api.calls.signalsForUser, { sessionToken: callee.token, userId: callee.userId as any });
    const sealed = rows.find((r: any) => r.kind === "offer");
    expect(sealed.sealed).toBe("QUJD");
    expect(sealed.payload).toBe("{}");
    const plain = rows.find((r: any) => r.kind === "ice");
    expect("sealed" in plain).toBe(false);
    expect(plain.payload).toBe('{"c":1}');
  });

  test("refuses a sealed row that leaks a payload, has no target, wrong kind or is oversized", async () => {
    const { t, caller, callee, callId } = await setup();
    const to = callee.deviceId;
    await expect(send(t, caller, callee, callId, { sealed: "QQ", targetDeviceId: to, payload: '{"sdp":"x"}' })).rejects.toThrow("SEALED_PAYLOAD");
    await expect(send(t, caller, callee, callId, { sealed: "QQ" })).rejects.toThrow("SEALED_NEEDS_TARGET");
    await expect(send(t, caller, callee, callId, { sealed: "QQ", targetDeviceId: to, kind: "bye" })).rejects.toThrow("SEALED_KIND");
    await expect(send(t, caller, callee, callId, { sealed: "Q".repeat(70000), targetDeviceId: to })).rejects.toThrow("SEALED_SIZE");
  });

  test("sealPlan: only call participants; allKeyed needs every ringable device keyed", async () => {
    const { t, caller, callee, callId } = await setup();
    const stranger = await signUp(t, "stranger");
    await expect(t.query(api.calls.sealPlan, { sessionToken: stranger.token, callId })).rejects.toThrow("NOT_A_PARTICIPANT");

    // No end-to-end account yet: nothing to seal to.
    await registerDevice(t, callee.userId, callee.deviceId);
    let plan = await t.query(api.calls.sealPlan, { sessionToken: caller.token, callId });
    expect(plan.allKeyed).toBe(false);
    expect(plan.askPublic).toBeNull();
    expect(plan.devices).toHaveLength(0);

    await enroll(t, callee);
    plan = await t.query(api.calls.sealPlan, { sessionToken: caller.token, callId });
    expect(plan.peerUserId).toBe(callee.userId);
    expect(plan.allKeyed).toBe(true);
    expect(plan.askPublic).not.toBeNull();
    expect(plan.devices.map((d: any) => d.deviceId)).toEqual([callee.deviceId]);
    expect(plan.holderDeviceId).toBeNull();

    // And in the other direction the peer is the caller.
    const back = await t.query(api.calls.sealPlan, { sessionToken: callee.token, callId });
    expect(back.peerUserId).toBe(caller.userId);
    expect(back.holderDeviceId).toBe(caller.deviceId);
  });

  test("a second, old-build device of the callee turns allKeyed off", async () => {
    const { t, caller, callee, callId } = await setup();
    await registerDevice(t, callee.userId, callee.deviceId);
    await enroll(t, callee);
    // A second signed-in handset that never registered end-to-end keys.
    await t.run(async (ctx: any) => {
      await ctx.db.insert("sessions", {
        userId: callee.userId,
        deviceId: "old-phone",
        tokenHash: "x",
        lastSeenAt: Date.now(),
        createdAt: Date.now(),
      } as any);
    });
    await registerDevice(t, callee.userId, "old-phone");
    const plan = await t.query(api.calls.sealPlan, { sessionToken: caller.token, callId });
    expect(plan.allKeyed).toBe(false);
    expect(plan.devices).toHaveLength(1);
  });
});
