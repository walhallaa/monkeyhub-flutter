import type { MutationCtx } from "./_generated/server";
import type { Id } from "./_generated/dataModel";
import { ACCOUNT_CHILD } from "./childGuard";
import { consume } from "./rateLimit";

/**
 * Abuse guard for accounts that are cheap to make.
 *
 * A username + password account costs a script nothing; an account behind an
 * Apple or Google identity costs a real one. So:
 *
 * - **Not social-linked** (no `socialIdentities` row): may not reach strangers
 *   (public rooms, message requests) and runs on the tighter caps below, for
 *   as long as it stays unlinked. Linking Apple or Google lifts all of it.
 * - **New** (first [NEW_ACCOUNT_MS], linked or not): the tighter caps only.
 *   Most odd new accounts in practice ARE social sign-ins (Dec 2026: 50 of 60),
 *   so the cap has to cover them too.
 *
 * "Linked" is read from `socialIdentities.by_user`, never stored on `users`:
 * link, unlink and account merge already keep that table right, so there is
 * no second copy to drift and nothing to backfill.
 *
 * Child accounts are exempt from the link gate: they cannot link a provider,
 * and their guardian's policy (`childGuard`) already decides what they reach.
 *
 * Cost: two indexed point reads, only on the rare actions that call this
 * (friend/message requests, room create/join, upload URLs). No writes, no
 * subscriptions, no idle cost. See the cost table in the backend handbook.
 */

/**
 * `TRUST_GUARD_OFF=1` turns every check here into a no-op: trusted, no reads,
 * no signup throttle. The backend tests run with it set (vitest.config.ts) so
 * their password-signup fixtures keep working; `trust.test.ts` turns it back
 * on. In production it is unset, and setting it is the kill switch if the
 * guard ever misfires.
 */
export const guardOff = () => process.env.TRUST_GUARD_OFF === "1";

export const ERR_SOCIAL_LINK_REQUIRED = "SOCIAL_LINK_REQUIRED";

/** How long an account counts as new. */
export const NEW_ACCOUNT_MS = 48 * 60 * 60 * 1000;

/** Caps for limited accounts, beside the normal ones at each call site. */
export const LIMITED_FRIEND_REQUESTS_PER_DAY = 5;
export const LIMITED_UPLOAD_URLS_PER_HOUR = 30;
export const LIMITED_ROOMS_CREATED_PER_DAY = 3;

/** Password-only signups: per device per day, and app-wide per hour. */
export const MAX_PASSWORD_SIGNUPS_PER_DEVICE_PER_DAY = 2;
export const MAX_PASSWORD_SIGNUPS_PER_HOUR = 10;

export type Trust = {
  /** Has at least one Apple or Google identity attached. */
  socialLinked: boolean;
  /** Runs on the tighter caps: unlinked, or younger than NEW_ACCOUNT_MS. */
  limited: boolean;
  /** A guardian-managed child account; never asked to link. */
  isChild: boolean;
};

export async function trustOf(
  ctx: Pick<MutationCtx, "db">,
  userId: Id<"users">,
  now: number = Date.now(),
): Promise<Trust> {
  if (guardOff()) return { socialLinked: true, limited: false, isChild: false };
  const user = await ctx.db.get(userId);
  const identity = await ctx.db
    .query("socialIdentities")
    .withIndex("by_user", (q) => q.eq("userId", userId))
    .first();
  const socialLinked = identity !== null;
  const isChild = user?.accountType === ACCOUNT_CHILD;
  const createdAt = user?.createdAt ?? 0;
  const isNew = now - createdAt < NEW_ACCOUNT_MS;
  return { socialLinked, isChild, limited: !socialLinked || isNew };
}

/** Throws SOCIAL_LINK_REQUIRED for an unlinked adult account. */
export function assertSocialLinked(trust: Trust): void {
  if (!trust.socialLinked && !trust.isChild) {
    throw new Error(ERR_SOCIAL_LINK_REQUIRED);
  }
}

/** [normal] for a trusted account, [limited] otherwise. */
export function capFor(trust: Trust, normal: number, limited: number): number {
  return trust.limited ? Math.min(normal, limited) : normal;
}

/**
 * The extra signup limit for username + password accounts. Social signups
 * skip it: each one already costs a real Apple or Google account.
 */
export async function throttlePasswordSignup(
  ctx: MutationCtx,
  deviceId: string,
): Promise<void> {
  if (guardOff()) return;
  await consume(
    ctx,
    `signup:pw:device:${deviceId}`,
    MAX_PASSWORD_SIGNUPS_PER_DEVICE_PER_DAY,
    24 * 60 * 60 * 1000,
  );
  await consume(ctx, "signup:pw:global", MAX_PASSWORD_SIGNUPS_PER_HOUR, 60 * 60 * 1000);
}
