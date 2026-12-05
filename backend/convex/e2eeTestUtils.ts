/**
 * Helpers shared by the E2EE tests. Not a test file, so no vitest import.
 */
import type { Id } from "./_generated/dataModel";
import { api } from "./_generated/api";

type T = any;

export const bytes = (n: number, fill = 1): ArrayBuffer => new Uint8Array(n).fill(fill).buffer as ArrayBuffer;

export interface Person {
  userId: Id<"users">;
  token: string;
  deviceId: string;
}

export async function signUp(t: T, username: string, deviceId = `device-${username}`, deviceSecret?: string): Promise<Person> {
  const r = await t.mutation(api.auth.signup, {
    username,
    name: username,
    passwordHash: `hash-${username}`,
    recoveryKeyHash: `recovery-${username}`,
    deviceId,
    ...(deviceSecret ? { deviceSecret } : {}),
  });
  return { userId: r.userId, token: r.token, deviceId };
}

const fillOf = (s: string) => (s.split("").reduce((n, c) => n + c.charCodeAt(0), 0) % 250) + 1;

/** createAccount (once) and registerDevice for `p`'s own install. Returns the device key id. */
export async function enroll(
  t: T,
  p: Person,
  opts: { regular?: number; lastResort?: boolean; deviceId?: string; sigFill?: number } = {},
): Promise<Id<"e2eeDevices">> {
  const has = await t.query(api.e2ee.myAccount, { sessionToken: p.token });
  if (!has) {
    await t.mutation(api.e2ee.createAccount, { sessionToken: p.token, askPublic: bytes(32, fillOf(p.userId)) });
  }
  const deviceId = opts.deviceId ?? p.deviceId;
  const r = await t.mutation(api.e2ee.registerDevice, {
    sessionToken: p.token,
    deviceId,
    sigPublic: bytes(32, opts.sigFill ?? fillOf(deviceId)),
    hpkePublic: bytes(32, 7),
    credential: bytes(64, 9),
    platform: "ios",
    keyPackages: [
      ...Array.from({ length: opts.regular ?? 3 }, (_, i) => ({ kp: bytes(300, (i % 200) + 1), lastResort: false })),
      ...(opts.lastResort === false ? [] : [{ kp: bytes(300, 250), lastResort: true }]),
    ],
  });
  return r.deviceKeyId;
}

export const all = (t: T, table: any): Promise<any[]> => t.run((ctx: any) => ctx.db.query(table).collect());
export const get = (t: T, id: any): Promise<any> => t.run((ctx: any) => ctx.db.get(id));
export const ins = (t: T, table: any, doc: any): Promise<any> => t.run((ctx: any) => ctx.db.insert(table, doc));

/** A private room with the given members, rows only (no counters). */
export async function rawRoom(t: T, name: string, members: [Id<"users">, string][]): Promise<Id<"rooms">> {
  const roomId = (await ins(t, "rooms", {
    name,
    createdBy: members[0][0],
    createdAt: 1,
    isPrivate: true,
    memberCount: members.length,
    lastSeq: 0,
  })) as Id<"rooms">;
  for (const [userId, role] of members) {
    await ins(t, "roomMembers", { roomId, userId, joinedAt: 1, role });
  }
  return roomId;
}

/** createGroup for a room from `creator` with `others` devices added. */
export async function makeGroup(
  t: T,
  creator: Person,
  creatorDevice: Id<"e2eeDevices">,
  roomId: Id<"rooms">,
  others: Id<"e2eeDevices">[],
) {
  return await t.mutation(api.e2ee.createGroup, {
    sessionToken: creator.token,
    roomId,
    suite: 1,
    senderDeviceKeyId: creatorDevice,
    groupInfo: bytes(100, 3),
    commit: bytes(50, 4),
    leaves: [creatorDevice, ...others].map((deviceKeyId, i) => ({ deviceKeyId, leafIndex: i })),
    welcomes: others.map((targetDeviceKeyId) => ({ targetDeviceKeyId, welcome: bytes(40, 5) })),
  });
}
