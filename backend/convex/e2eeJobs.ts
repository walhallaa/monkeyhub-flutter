import { v } from "convex/values";
import { internal } from "./_generated/api";
import { internalMutation } from "./dbHooks";
import { TEARDOWN_PAGE, purgeMlsGroup, sweepRevokedDevice } from "./e2eeCore";

/**
 * Self-rescheduling E2EE batches (R12, R16): range jobs that finish one
 * transaction's worth and hand the rest to the next. Idle cost is zero; they
 * exist only while a revoke or a group teardown has more to do.
 */

const REVOKE_WRITES_PER_RUN = 300;

/**
 * Finish a revoked device's cleanup: packages, welcomes and leaf flags in
 * bounded slices (25 leaves per mutation), rescheduling itself while more is
 * owed. Idempotent; a device already deleted ends it.
 */
export const finishRevoke = internalMutation({
  args: { deviceKeyId: v.id("e2eeDevices"), after: v.optional(v.number()) },
  returns: v.null(),
  handler: async (ctx, { deviceKeyId, after }) => {
    const slice = await sweepRevokedDevice(ctx.db, deviceKeyId, after, REVOKE_WRITES_PER_RUN);
    if (slice.more) {
      await ctx.scheduler.runAfter(0, internal.e2eeJobs.finishRevoke, { deviceKeyId, after: slice.last });
    }
    return null;
  },
});

const WRITES_PER_RUN = 400;

/** Finish deleting a group whose request is gone (see `deleteRequestGroups`). */
export const purgeGroup = internalMutation({
  args: { groupId: v.id("mlsGroups") },
  returns: v.null(),
  handler: async (ctx, { groupId }) => {
    let writes = 0;
    const b = {
      spent: () => writes >= WRITES_PER_RUN,
      read: () => {},
      write: (n = 1) => {
        writes += n;
      },
    };
    const done = await purgeMlsGroup(ctx.db, groupId, b, TEARDOWN_PAGE);
    if (!done) await ctx.scheduler.runAfter(0, internal.e2eeJobs.purgeGroup, { groupId });
    return null;
  },
});
