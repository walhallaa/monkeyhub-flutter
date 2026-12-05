/**
 * The three string-aware E2EE checks the generic reference scan cannot do
 * (docs/design/e2ee.html 7.2, item 7). Paged, report-only: they count and give
 * a few example ids, and never write. `integrity.ts` runs them after the
 * reference tables, as extra pages of the same run.
 *
 *  1. every live `e2eeDevices` row has a live session for (userId, deviceId)
 *     (`deviceId` is a string, so no `v.id` scan sees it; rule E2);
 *  2. leaf flags agree with device state: a leaf of a revoked device, or with
 *     no device, must be `removalPending`; a pending leaf of a live device is
 *     only right when its user has left the room (the membership writers flag
 *     those), so a pending leaf of a live device whose user is still a member
 *     is a violation;
 *  3. roster and leaves: in each active group, every member that has a live
 *     device has a live leaf, and no leaf that is not pending belongs to a
 *     non-member.
 */
import type { Doc } from "./_generated/dataModel";
import type { MutationCtx } from "./_generated/server";

export interface CheckCount {
  key: string;
  checked: number;
  dangling: number;
  inGrace: number;
  examples: string[];
}

export interface E2eeCheck {
  /** Counter key, shown with the violations of the run. */
  key: string;
  table: "e2eeDevices" | "mlsLeaves" | "mlsGroups";
  pageSize: number;
  run(ctx: MutationCtx, docs: any[], c: CheckCount): Promise<void>;
}

const MAX_EXAMPLES = 5;
const MEMBERS_CAP = 300;
const LEAVES_CAP = 600;

function flag(c: CheckCount, example: string): void {
  c.dangling++;
  if (c.examples.length < MAX_EXAMPLES) c.examples.push(example);
}

export const E2EE_CHECKS: E2eeCheck[] = [
  {
    key: "e2ee.liveDeviceHasLiveSession",
    table: "e2eeDevices",
    pageSize: 100,
    async run(ctx, docs: Doc<"e2eeDevices">[], c) {
      for (const d of docs) {
        if (d.revokedAt !== undefined) continue;
        c.checked++;
        const live = await ctx.db
          .query("sessions")
          .withIndex("by_device", (q) => q.eq("deviceId", d.deviceId).eq("revokedAt", undefined))
          .take(20);
        if (!live.some((s) => s.userId === d.userId)) flag(c, String(d._id));
      }
    },
  },
  {
    key: "e2ee.leafFlagMatchesDevice",
    table: "mlsLeaves",
    pageSize: 100,
    async run(ctx, docs: Doc<"mlsLeaves">[], c) {
      for (const l of docs) {
        c.checked++;
        const device = l.deviceKeyId ? await ctx.db.get(l.deviceKeyId) : null;
        if (!device || device.revokedAt !== undefined) {
          if (!l.removalPending) flag(c, String(l._id));
          continue;
        }
        if (!l.removalPending) continue;
        // A live device's leaf is pending only after its user left the room.
        const group = await ctx.db.get(l.groupId);
        if (!group?.roomId || group.status !== "active") continue;
        const roomId = group.roomId;
        const member = await ctx.db
          .query("roomMembers")
          .withIndex("by_room_user", (q) => q.eq("roomId", roomId).eq("userId", device.userId))
          .first();
        if (member) flag(c, String(l._id));
      }
    },
  },
  {
    key: "e2ee.rosterMatchesLeaves",
    table: "mlsGroups",
    pageSize: 5,
    async run(ctx, docs: Doc<"mlsGroups">[], c) {
      for (const g of docs) {
        if (g.status !== "active" || !g.roomId) continue;
        const roomId = g.roomId;
        c.checked++;
        const members = await ctx.db
          .query("roomMembers")
          .withIndex("by_room_user", (q) => q.eq("roomId", roomId))
          .take(MEMBERS_CAP);
        const leaves = await ctx.db
          .query("mlsLeaves")
          .withIndex("by_group", (q) => q.eq("groupId", g._id))
          .take(LEAVES_CAP);
        const memberIds = new Set(members.map((m) => m.userId as string));
        const withLive = new Set<string>();
        for (const l of leaves) {
          if (!l.removalPending && l.userId) withLive.add(l.userId);
          if (!l.removalPending && (!l.userId || !memberIds.has(l.userId))) {
            flag(c, `${g._id}:leaf ${l._id} of a non-member`);
          }
        }
        for (const m of members) {
          if (withLive.has(m.userId)) continue;
          const device = await ctx.db
            .query("e2eeDevices")
            .withIndex("by_user_live", (q) => q.eq("userId", m.userId).eq("revokedAt", undefined))
            .first();
          if (device) flag(c, `${g._id}:member ${m.userId} has no live leaf`);
        }
      }
    },
  },
];
