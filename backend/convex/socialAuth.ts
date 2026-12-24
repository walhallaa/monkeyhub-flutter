import { syncProfile } from "./profilesCore";
/**
 * Sign in with Apple / Google.
 *
 * Deliberately NOT a new auth model. Every function here ends by returning the
 * same `{userId, username, name}` tuple `auth.login` and
 * `family.redeemPairingCode` already return, so the client's session plumbing is
 * identical for all three paths and no existing backend signature changes. The
 * `userId`-as-argument trust model is untouched — fixing that is its own project
 * (see ACCOUNT_LIFECYCLE_AUDIT.md §8), and coupling it to a feature launch would
 * fork the authorization story across 89 call sites mid-flight.
 *
 * ADULTS ONLY, and not by preference: Apple does not permit Sign in with Apple
 * for under-13 Child Accounts at all, and Google's User Data Policy says the
 * same for child-directed apps. Children keep guardian-issued pairing codes,
 * which is also the right product answer — a child binding their own external
 * identity would route around guardianship.
 *
 * The two-step shape (`signIn` may answer `needsUsername`, then
 * `completeSignUp`) exists because Apple/Google give us a subject and maybe an
 * email, but this app's public identity is a user-chosen `username`. Rather than
 * mint a claim ticket the client could forge, `completeSignUp` simply re-verifies
 * the same ID token — stateless, and no extra table.
 */

import { searchNameOf } from "./userSearch";
import { internalAction, internalQuery } from "./_generated/server";
import { internalMutation } from "./dbHooks";
import { action, mutation, publicAction, query } from "./functions";
import { assertIdentityNotBanned, assertSignupNotBanned, mintSession } from "./sessionCore";
import { v, type Infer } from "convex/values";
import { markOnline } from "./presenceCore";
import { internal } from "./_generated/api";
import { ACCOUNT_CHILD, ERR_MUST_PAIR, ERR_NOT_ALLOWED } from "./childGuard";
import { deleteOwnAccount } from "./auth";
import { verifyIdToken, PROVIDER_APPLE, type Provider } from "./idToken";
import {
  exchangeAuthorizationCode,
  revokeRefreshToken,
  refreshTokenStillValid,
} from "./appleTokens";
import { assertNotLocked, clearFailures, loginKey, noteFailure } from "./rateLimit";
import { assertCleanName } from "./contentFilter";
import { termsStamp } from "./terms";
import { signupAgeStamp } from "./ageCore";
import {
  ERR_DISPLAY_NAME_RESERVED,
  ERR_USERNAME_RESERVED,
  isReservedName,
} from "./systemAccount";
import { isRetiredHandle } from "./retiredHandles";
import { verifyPassword } from "./passwords";
import { refusal } from "./rateLimit";
import { offerMerge } from "./accountMergeLink";
import { mergeOfferValidator } from "./accountMergeTypes";
import { throttleSignup } from "./rateLimit";

/**
 * Parked in `users.passwordHash`, which is non-optional, for accounts that have
 * only ever signed in with a provider. Exactly the trick child accounts use
 * (`family.ts CHILD_PASSWORD_SENTINEL`), and safe for the same reason: a real
 * stored value is always a 64-char hex SHA-256, so no password can ever hash to
 * this literal.
 */
export const SOCIAL_ONLY_PASSWORD_SENTINEL = "__SOCIAL_NO_PASSWORD__";

/** Told to a user whose account has no password, so the UI can point at the right button. */
export const ERR_USE_SOCIAL = "USE_SOCIAL_SIGN_IN";
export const ERR_ALREADY_LINKED = "SOCIAL_ALREADY_LINKED";
export const ERR_LINKED_ELSEWHERE = "SOCIAL_LINKED_TO_OTHER_ACCOUNT";
export const ERR_NOT_LINKED = "SOCIAL_NOT_LINKED";
export const ERR_LAST_CREDENTIAL = "SOCIAL_LAST_CREDENTIAL";
/** The re-authorisation sign-in is not one of THIS account's. */
export const ERR_PROOF_MISMATCH = "SOCIAL_PROOF_MISMATCH";

const providerValidator = v.union(v.literal("apple"), v.literal("google"));

/** Once a day per identity is well inside what Apple's TN3194 contemplates. */
const APPLE_REFRESH_CHECK_INTERVAL_MS = 24 * 60 * 60 * 1000;

const authResultValidator = v.object({
  status: v.literal("signedIn"),
  userId: v.id("users"),
  username: v.string(),
  name: v.string(),
  accountType: v.string(),
  // The bearer token, minted by whichever internal mutation established the
  // session. Returned exactly once — only its hash is kept server-side.
  token: v.string(),
});

const signInResultValidator = v.union(
  authResultValidator,
  v.object({
    status: v.literal("needsUsername"),
    suggestedName: v.optional(v.string()),
    email: v.optional(v.string()),
  }),
);

/**
 * Trim, and a 32-char ceiling. The ONE shape rule a handle has to satisfy.
 *
 * Exported because `users.applyUsernameChange` shares it: a handle accepted at
 * rename must be exactly one that would have been accepted at creation, and two
 * copies of this would drift the first time either moved.
 *
 * Not constrained to one alphabet: a handle may be Arabic, Japanese or
 * Turkish. But it is one word of letters, digits and `_`, the same characters
 * the app's @mention matcher reads (`lib/models/mention.dart`, `_wordChar`).
 * Before 2026-11-17 anything visible was allowed, and "El jefferies" signed up
 * with a space: a handle nobody could @mention. Existing handles are not
 * touched; this runs only where a handle is chosen (signup, child account,
 * rename). The class also refuses the invisible (control and format
 * characters, zero-width joiners, direction overrides).
 */
export function normaliseUsername(raw: string): string {
  const username = raw.trim();
  if (username.length === 0 || username.length > 32) {
    throw new Error("USERNAME_INVALID");
  }
  if (!USERNAME_SHAPE.test(username)) {
    throw new Error("USERNAME_INVALID");
  }
  return username;
}

/** One word: letters of any script, digits, underscore. */
const USERNAME_SHAPE = /^[\p{L}\p{N}_]+$/u;

/**
 * Refuses a handle that differs from an existing one only by letter case.
 *
 * Lookups are exact, so "MuratCanKoc" was a separate, free handle beside
 * "muratcankoc", and in a friend request the two read the same. Only the
 * lowercase spelling is probed: cheap, and it covers the handles worth
 * copying, which are overwhelmingly typed in lowercase.
 */
export async function assertNoCaseTwin(ctx: any, username: string) {
  const lower = username.toLowerCase();
  if (lower === username) return;
  const twin = await ctx.db
    .query("users")
    .withIndex("by_username", (q: any) => q.eq("username", lower))
    .first();
  if (twin) throw new Error("USERNAME_TAKEN");
}

/**
 * Apple only, and only worth attempting when we don't already hold one. Never
 * throws — see the module comment in appleTokens.ts for why capture failure must
 * not fail a sign-in.
 */
async function captureAppleRefresh(
  provider: Provider,
  authorizationCode: string | undefined,
  audience: string,
): Promise<string | undefined> {
  if (provider !== PROVIDER_APPLE || !authorizationCode) return undefined;
  return (await exchangeAuthorizationCode(authorizationCode, audience)) ?? undefined;
}

// ────────────────────────────── public actions ──────────────────────────────

/**
 * Verify a provider token and either sign the user in or ask for a username.
 *
 * An ACTION rather than a mutation because verification fetches the provider's
 * JWKS, and only actions can `fetch`.
 */
export const signIn = publicAction({
  args: {
    // Binds the minted session to this device.
    deviceId: v.string(),
    // Per-install secret (64 hex chars) proving this really is the install
    // that owns `deviceId`; see `sessionCore.mintSession`. Optional so older
    // builds keep signing in.
    deviceSecret: v.optional(v.string()),
    provider: providerValidator,
    idToken: v.string(),
    rawNonce: v.optional(v.string()),
    // Apple only. Apple returns a fresh one on every authorization, but this
    // app's sessions never expire, so a user who signs in once may never present
    // another — capture it whenever it shows up.
    authorizationCode: v.optional(v.string()),
    // Apple only, and ONLY on the very first authorization for this Apple ID.
    // Never sent again, by anyone, ever. Used purely to prefill the username step.
    fullName: v.optional(v.string()),
  },
  returns: signInResultValidator,
  // Annotated to break a self-referential inference cycle — see the note on
  // `Infer` above; `internal.socialAuth` includes this very action.
  handler: async (
    ctx,
    args,
  ): Promise<Infer<typeof signInResultValidator>> => {
    const identity = await verifyIdToken(args.provider, args.idToken, args.rawNonce);

    const existing = await ctx.runQuery(internal.socialAuth.findIdentity, {
      provider: identity.provider,
      subject: identity.subject,
    });

    if (!existing) {
      return {
        status: "needsUsername" as const,
        suggestedName: args.fullName,
        email: identity.email,
      };
    }

    const appleRefreshToken = existing.hasAppleRefreshToken
      ? undefined
      : await captureAppleRefresh(args.provider, args.authorizationCode, identity.audience);

    return await ctx.runMutation(internal.socialAuth.touchIdentity, {
      deviceId: args.deviceId,
      deviceSecret: args.deviceSecret,
      identityId: existing.identityId,
      email: identity.email,
      isPrivateRelay: identity.isPrivateRelay,
      emailVerified: identity.emailVerified,
      appleRefreshToken,
    });
  },
});

/**
 * Second half of a first-time social sign-up: create the account.
 *
 * Re-verifies the SAME token rather than trusting a handle from `signIn`. Apple
 * ID tokens live 24h and Google's an hour, so there is ample room for a user to
 * pick a username.
 */
export const completeSignUp = publicAction({
  args: {
    // Binds the minted session to this device.
    deviceId: v.string(),
    // Per-install secret (64 hex chars) proving this really is the install
    // that owns `deviceId`; see `sessionCore.mintSession`. Optional so older
    // builds keep signing in.
    deviceSecret: v.optional(v.string()),
    provider: providerValidator,
    idToken: v.string(),
    rawNonce: v.optional(v.string()),
    authorizationCode: v.optional(v.string()),
    username: v.string(),
    name: v.optional(v.string()),
    // The EULA checkbox on the username step. See `terms.ts`.
    termsVersion: v.optional(v.number()),
    // The age step. Optional for old builds; see `ageCore.signupAgeStamp`.
    birthYear: v.optional(v.number()),
    birthMonth: v.optional(v.number()),
  },
  returns: authResultValidator,
  // Annotated to break a self-referential inference cycle — see the note on
  // `Infer` above; `internal.socialAuth` includes this very action.
  handler: async (
    ctx,
    args,
  ): Promise<Infer<typeof authResultValidator>> => {
    const identity = await verifyIdToken(args.provider, args.idToken, args.rawNonce);
    const appleRefreshToken = await captureAppleRefresh(
      args.provider,
      args.authorizationCode,
      identity.audience,
    );

    return await ctx.runMutation(internal.socialAuth.createWithIdentity, {
      deviceId: args.deviceId,
      deviceSecret: args.deviceSecret,
      provider: identity.provider,
      subject: identity.subject,
      email: identity.email,
      isPrivateRelay: identity.isPrivateRelay,
      emailVerified: identity.emailVerified,
      username: args.username,
      name: args.name,
      appleRefreshToken,
      termsVersion: args.termsVersion,
      birthYear: args.birthYear,
      birthMonth: args.birthMonth,
    });
  },
});

/**
 * Attaches a provider to an account proved with username + password, and signs
 * in. The path for "I already have an account".
 *
 * This is the most common real-world first tap of a provider button by a long
 * way — an existing user of months tapping "Continue with Apple" — and its
 * absence was a dead end: they reached the username step, found their own
 * username taken, and had nowhere to go.
 *
 * Distinct from [link] because the caller is NOT signed in here and has no
 * `userId` to offer; the username is the lookup and the password is the proof.
 */
export const linkExistingAccount = publicAction({
  args: {
    // Binds the minted session to this device.
    deviceId: v.string(),
    // Per-install secret (64 hex chars) proving this really is the install
    // that owns `deviceId`; see `sessionCore.mintSession`. Optional so older
    // builds keep signing in.
    deviceSecret: v.optional(v.string()),
    provider: providerValidator,
    idToken: v.string(),
    rawNonce: v.optional(v.string()),
    authorizationCode: v.optional(v.string()),
    username: v.string(),
    passwordHash: v.string(),
  },
  returns: authResultValidator,
  // Annotated to break a self-referential inference cycle — see the note on
  // `Infer` above; `internal.socialAuth` includes this very action.
  handler: async (
    ctx,
    args,
  ): Promise<Infer<typeof authResultValidator>> => {
    const identity = await verifyIdToken(args.provider, args.idToken, args.rawNonce);
    const appleRefreshToken = await captureAppleRefresh(
      args.provider,
      args.authorizationCode,
      identity.audience,
    );
    return await ctx.runMutation(internal.socialAuth.attachToExistingAccount, {
      deviceId: args.deviceId,
      deviceSecret: args.deviceSecret,
      username: args.username,
      passwordHash: args.passwordHash,
      provider: identity.provider,
      subject: identity.subject,
      email: identity.email,
      isPrivateRelay: identity.isPrivateRelay,
      emailVerified: identity.emailVerified,
      appleRefreshToken,
    });
  },
});

/**
 * Delete a SUSPENDED Apple/Google account without a session. The counterpart of
 * `auth.deleteSuspendedAccount` for accounts with no password: a banned user
 * whose revoked session row was garbage-collected signs in with the provider
 * again, and this verifies that token and deletes the account it belongs to.
 *
 * The provider token IS the proof and is spent here: nothing is minted or
 * returned. Only a suspended, non-child account is accepted. No rate limit of
 * its own: a provider-signed token cannot be guessed, a refusal changes nothing,
 * and a success deletes the account, so there is nothing to grind on.
 */
export const deleteSuspendedAccount = publicAction({
  args: {
    provider: providerValidator,
    idToken: v.string(),
    rawNonce: v.optional(v.string()),
  },
  returns: v.null(),
  handler: async (ctx, args): Promise<null> => {
    const identity = await verifyIdToken(args.provider, args.idToken, args.rawNonce);
    const existing = await ctx.runQuery(internal.socialAuth.findIdentity, {
      provider: identity.provider,
      subject: identity.subject,
    });
    if (!existing) throw new Error(ERR_NOT_LINKED);
    await ctx.runMutation(internal.socialAuth.deleteSuspendedByIdentity, {
      userId: existing.userId,
    });
    return null;
  },
});

export const deleteSuspendedByIdentity = internalMutation({
  args: { userId: v.id("users") },
  returns: v.null(),
  handler: async (ctx, { userId }) => {
    const user = await ctx.db.get(userId);
    if (!user) throw new Error("USER_NOT_FOUND");
    if (user.accountType === ACCOUNT_CHILD) throw new Error(ERR_MUST_PAIR);
    // Suspended or restricted for age: see `auth.deleteSuspendedAccount`.
    const locked = user.suspendedAt !== undefined || user.ageRestrictedAt !== undefined;
    if (!locked || user.deletingAt !== undefined) {
      throw new Error(ERR_NOT_ALLOWED);
    }
    await deleteOwnAccount(ctx, userId);
    return null;
  },
});

/**
 * Attach a provider to an EXISTING account, from Profile.
 *
 * Gated, beyond the session, by a fresh proof that the person holding the
 * phone owns THIS account: the password, or (for an account that signs in only
 * with Apple/Google, whose stored password is a sentinel nobody can type) a
 * fresh token from a provider already linked to it, the same equal-strength
 * proof `changeUsernameWithIdentity` uses. Without a gate this would be an
 * account-takeover primitive: whoever picked up an unlocked phone could bolt
 * their own Apple ID onto the account and sign in as it forever.
 *
 * `offerMerge`: when the sign-in being linked already belongs to ANOTHER
 * account, answer with a merge offer (`accountMergeLink.ts`) instead of
 * `SOCIAL_LINKED_TO_OTHER_ACCOUNT`. Builds that don't send it keep the error.
 */
export const link = action({
  args: {
    userId: v.id("users"),
    passwordHash: v.optional(v.string()),
    provider: providerValidator,
    idToken: v.string(),
    rawNonce: v.optional(v.string()),
    authorizationCode: v.optional(v.string()),
    // The re-authorisation, for accounts without a password.
    proofProvider: v.optional(providerValidator),
    proofIdToken: v.optional(v.string()),
    proofRawNonce: v.optional(v.string()),
    offerMerge: v.optional(v.boolean()),
  },
  returns: v.union(v.null(), mergeOfferValidator),
  handler: async (ctx, args): Promise<Infer<typeof mergeOfferValidator> | null> => {
    const identity = await verifyIdToken(args.provider, args.idToken, args.rawNonce);
    const proof =
      args.proofProvider !== undefined && args.proofIdToken !== undefined
        ? await verifyIdToken(args.proofProvider, args.proofIdToken, args.proofRawNonce)
        : null;
    const appleRefreshToken = await captureAppleRefresh(
      args.provider,
      args.authorizationCode,
      identity.audience,
    );

    return await ctx.runMutation(internal.socialAuth.attachIdentity, {
      userId: args.userId,
      passwordHash: args.passwordHash,
      proofProvider: proof?.provider,
      proofSubject: proof?.subject,
      provider: identity.provider,
      subject: identity.subject,
      email: identity.email,
      isPrivateRelay: identity.isPrivateRelay,
      emailVerified: identity.emailVerified,
      appleRefreshToken,
      offerMerge: args.offerMerge,
    });
  },
});

/**
 * Change the handle on an account that signs in with Apple or Google.
 *
 * The counterpart to `auth.changeUsername`, and it exists because that one
 * cannot serve these accounts: their `passwordHash` is
 * [SOCIAL_ONLY_PASSWORD_SENTINEL], a known constant, so there is nothing to
 * type and nothing a comparison would prove. `link` and `unlink` above have the
 * same hole and simply leave those users unable to use them; a rename must not
 * inherit that dead end, because unlike linking it is a thing every account
 * eventually wants.
 *
 * The proof is a FRESH provider token rather than a password, and it is
 * equal-strength: verified against the provider's live JWKS, then required to
 * resolve — through the same `socialIdentities` row that signs this account in —
 * back to the very `userId` being renamed. Holding a stray id gets you nowhere
 * without also holding the Apple or Google account behind it.
 *
 * An ACTION, not a mutation, because [verifyIdToken] fetches the JWKS.
 */
export const changeUsernameWithIdentity = action({
  args: {
    userId: v.id("users"),
    provider: providerValidator,
    idToken: v.string(),
    rawNonce: v.optional(v.string()),
    username: v.string(),
  },
  returns: v.object({ username: v.string() }),
  // Annotated to break a self-referential inference cycle — see the note on
  // `Infer` above; `internal.socialAuth` includes this very action.
  handler: async (ctx, args): Promise<{ username: string }> => {
    const identity = await verifyIdToken(args.provider, args.idToken, args.rawNonce);

    const existing = await ctx.runQuery(internal.socialAuth.findIdentity, {
      provider: identity.provider,
      subject: identity.subject,
    });
    if (!existing) throw new Error(ERR_NOT_LINKED);
    // THE gate. A verified token only proves you hold that Apple/Google
    // account; this is what proves the account you hold is the one being
    // renamed. Without the comparison the whole function degrades to "anyone
    // with any provider account may rename any userId".
    if (existing.userId !== args.userId) {
      throw new Error(ERR_LINKED_ELSEWHERE);
    }

    // Separate transaction from the verification, unavoidably — an action
    // cannot hold one. That is the same shape as `link`, and harmless here:
    // the worst a race can do is apply a rename the user asked for twice.
    return await ctx.runMutation(internal.users.applyUsernameChange, {
      userId: args.userId,
      username: args.username,
    });
  },
});

/**
 * Detach a provider. Password-gated like `link`, and refuses to strand the
 * account: an account whose only credential is the identity being removed would
 * become unreachable forever, since there is no email and therefore no reset
 * mail.
 */
export const unlink = mutation({
  args: {
    userId: v.id("users"),
    passwordHash: v.string(),
    provider: providerValidator,
  },
  returns: v.union(v.null(), v.object({ __refused: v.string() })),
  handler: async (ctx, { userId, passwordHash, provider }) => {
    const user = await ctx.db.get(userId);
    if (!user) throw new Error("USER_NOT_FOUND");
    if (user.accountType === ACCOUNT_CHILD) throw new Error(ERR_MUST_PAIR);

    // Shares the LOGIN bucket rather than owning one, so this cannot be used as
    // a password-guessing oracle that sidesteps the login limiter.
    const key = loginKey(user._id);
    await assertNotLocked(ctx, key);
    if (!(await verifyPassword(user.passwordHash, passwordHash))) {
      await noteFailure(ctx, key);
      return refusal("WRONG_PASSWORD");
    }
    await clearFailures(ctx, key);

    const rows = await ctx.db
      .query("socialIdentities")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .collect();
    const target = rows.find((r) => r.provider === provider);
    if (!target) throw new Error(ERR_NOT_LINKED);

    // A real password (not the sentinel) is itself a way back in, so it alone
    // satisfies this. Otherwise at least one other identity must remain.
    const hasPassword = user.passwordHash !== SOCIAL_ONLY_PASSWORD_SENTINEL;
    if (!hasPassword && rows.length <= 1) throw new Error(ERR_LAST_CREDENTIAL);

    await ctx.db.delete(target._id);
    return null;
  },
});

/**
 * Which providers this account has attached — drives the Profile rows.
 *
 * Deliberately does NOT return the provider email. Like every other function
 * here it takes `userId` as a client-supplied argument (the app-wide model), so
 * anyone who knows an id can call it — and `users.getProfile` goes to real
 * trouble with a self/guardian/friend visibility check before revealing far less
 * sensitive fields. Leaking "this account's Apple ID is x@y.com" to any caller
 * would be a step down from that bar. The provider name alone is enough to draw
 * the Profile row; the address is not needed to render "Apple · Linked".
 */
export const linkedProviders = query({
  args: { userId: v.id("users") },
  returns: v.array(
    v.object({
      provider: v.string(),
      createdAt: v.number(),
    }),
  ),
  handler: async (ctx, { userId }) => {
    const rows = await ctx.db
      .query("socialIdentities")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .collect();
    return rows.map((r) => ({
      provider: r.provider,
      createdAt: r.createdAt,
    }));
  },
});

// ───────────────────────────── internal plumbing ─────────────────────────────

/**
 * Revokes an Apple grant. Scheduled by `purgeUser` rather than called inline,
 * because revocation needs `fetch` and the teardown is a mutation.
 *
 * Takes the token by value, not a row id, precisely because the row is being
 * deleted in the same transaction that schedules this — by the time it runs
 * there is nothing left to read.
 *
 * Never throws. A failure here must not retry-loop a scheduled job forever, and
 * must never be able to block or undo an account deletion; the user's right to
 * delete outranks our ability to tell Apple about it. It is logged loudly so a
 * systematic failure (expired .p8, wrong key id) is visible in the logs.
 */
export const revokeAppleGrant = internalAction({
  args: { refreshToken: v.string() },
  returns: v.null(),
  handler: async (_ctx, { refreshToken }) => {
    const ok = await revokeRefreshToken(refreshToken);
    if (!ok) {
      console.error(
        "[socialAuth] Apple grant revocation failed for a deleted account. " +
          "The account is gone; the Apple grant may not be.",
      );
    }
    return null;
  },
});

/**
 * Apple TN3194 asks that stored refresh tokens be validated periodically rather
 * than only at deletion time, so that a grant the user revoked from their own
 * Apple ID settings is noticed rather than sat on.
 *
 * Batched and bounded with `.take` for the reason spelled out at
 * `users.sweepStalePresence`: an unbounded `.collect()` eventually blows the
 * read limit, at which point the sweep silently stops working and nobody
 * notices.
 *
 * Only a definitive 400/invalid_grant clears the token. A 5xx or a network
 * blip returns null and is left alone — treating "Apple was down" as "the user
 * revoked us" would throw away the only token that can ever revoke that grant.
 */
export const validateAppleGrants = internalAction({
  args: {},
  returns: v.null(),
  handler: async (ctx) => {
    const due = await ctx.runQuery(internal.socialAuth.appleGrantsDueForCheck, {
      before: Date.now() - APPLE_REFRESH_CHECK_INTERVAL_MS,
      limit: 50,
    });
    for (const row of due) {
      const valid = await refreshTokenStillValid(row.appleRefreshToken);
      if (valid === null) continue; // inconclusive — try again next sweep
      await ctx.runMutation(internal.socialAuth.recordAppleGrantCheck, {
        identityId: row.identityId,
        stillValid: valid,
      });
    }
    return null;
  },
});

export const appleGrantsDueForCheck = internalQuery({
  args: { before: v.number(), limit: v.number() },
  returns: v.array(
    v.object({
      identityId: v.id("socialIdentities"),
      appleRefreshToken: v.string(),
    }),
  ),
  handler: async (ctx, { before, limit }) => {
    // No index on (provider, appleRefreshCheckedAt): this table is small and
    // Apple-with-a-token is a fraction of it. Revisit if it ever grows enough
    // for the scan to show up.
    const rows = await ctx.db
      .query("socialIdentities")
      .withIndex("by_provider_subject", (q) => q.eq("provider", PROVIDER_APPLE))
      .take(500);
    return rows
      .filter(
        (r) =>
          r.appleRefreshToken !== undefined &&
          (r.appleRefreshCheckedAt ?? 0) < before,
      )
      .slice(0, limit)
      .map((r) => ({
        identityId: r._id,
        appleRefreshToken: r.appleRefreshToken!,
      }));
  },
});

export const recordAppleGrantCheck = internalMutation({
  args: { identityId: v.id("socialIdentities"), stillValid: v.boolean() },
  returns: v.null(),
  handler: async (ctx, { identityId, stillValid }) => {
    const row = await ctx.db.get(identityId);
    if (!row) return null;
    await ctx.db.patch(identityId, {
      appleRefreshCheckedAt: Date.now(),
      // Apple says the grant is gone. Drop the dead token but KEEP the identity
      // row: the (provider, subject) mapping is what lets this person sign in
      // again, and deleting it would silently orphan their account. They simply
      // have no revocable grant until they next authorize.
      ...(stillValid ? {} : { appleRefreshToken: undefined }),
    });
    return null;
  },
});

export const findIdentity = internalQuery({
  args: { provider: v.string(), subject: v.string() },
  returns: v.union(
    v.null(),
    v.object({
      identityId: v.id("socialIdentities"),
      userId: v.id("users"),
      hasAppleRefreshToken: v.boolean(),
    }),
  ),
  handler: async (ctx, { provider, subject }) => {
    const row = await ctx.db
      .query("socialIdentities")
      .withIndex("by_provider_subject", (q) =>
        q.eq("provider", provider).eq("subject", subject),
      )
      .first();
    if (!row) {
      // Not signed up (or deleted): a ban outlives the account it was for.
      await assertIdentityNotBanned(ctx, provider, subject);
      return null;
    }
    return {
      identityId: row._id,
      userId: row.userId,
      hasAppleRefreshToken: row.appleRefreshToken !== undefined,
    };
  },
});

export const touchIdentity = internalMutation({
  args: {
    deviceId: v.string(),
    // Per-install secret (64 hex chars) proving this really is the install
    // that owns `deviceId`; see `sessionCore.mintSession`. Optional so older
    // builds keep signing in.
    deviceSecret: v.optional(v.string()),
    identityId: v.id("socialIdentities"),
    email: v.optional(v.string()),
    isPrivateRelay: v.optional(v.boolean()),
    emailVerified: v.optional(v.boolean()),
    appleRefreshToken: v.optional(v.string()),
  },
  returns: authResultValidator,
  handler: async (ctx, args) => {
    const row = await ctx.db.get(args.identityId);
    if (!row) throw new Error("SOCIAL_IDENTITY_GONE");

    const user = await ctx.db.get(row.userId);
    if (!user) throw new Error("USER_NOT_FOUND");
    // Defence in depth: we never create an identity on a child account, but a
    // conversion could in principle produce one, and a child must never reach a
    // password-free sign-in path.
    if (user.accountType === ACCOUNT_CHILD) throw new Error(ERR_MUST_PAIR);

    const now = Date.now();
    await ctx.db.patch(args.identityId, {
      lastUsedAt: now,
      // Apple withholds the email after the first authorization, so only
      // overwrite when the provider actually told us something.
      ...(args.email !== undefined ? { email: args.email } : {}),
      ...(args.isPrivateRelay !== undefined
        ? { isPrivateRelay: args.isPrivateRelay }
        : {}),
      // Only alongside an email: Apple's later tokens carry neither.
      ...(args.email !== undefined && args.emailVerified !== undefined
        ? { emailVerified: args.emailVerified }
        : {}),
      ...(args.appleRefreshToken !== undefined
        ? { appleRefreshToken: args.appleRefreshToken, appleRefreshCheckedAt: now }
        : {}),
    });
    await markOnline(ctx, user._id, { now });

    return {
      status: "signedIn" as const,
      userId: user._id,
      username: user.username,
      name: user.name ?? user.username,
      accountType: user.accountType ?? "adult",
      token: await mintSession(ctx, user._id, args.deviceId, args.deviceSecret),
    };
  },
});

export const createWithIdentity = internalMutation({
  args: {
    deviceId: v.string(),
    // Per-install secret (64 hex chars) proving this really is the install
    // that owns `deviceId`; see `sessionCore.mintSession`. Optional so older
    // builds keep signing in.
    deviceSecret: v.optional(v.string()),
    provider: v.string(),
    subject: v.string(),
    email: v.optional(v.string()),
    isPrivateRelay: v.optional(v.boolean()),
    emailVerified: v.optional(v.boolean()),
    username: v.string(),
    name: v.optional(v.string()),
    appleRefreshToken: v.optional(v.string()),
    termsVersion: v.optional(v.number()),
    birthYear: v.optional(v.number()),
    birthMonth: v.optional(v.number()),
  },
  returns: authResultValidator,
  handler: async (ctx, args) => {
    const username = normaliseUsername(args.username);
    const terms = termsStamp(args.termsVersion);
    // Under 13 is refused before anything is written. See `ageCore.ts`.
    const age = signupAgeStamp(args.birthYear, args.birthMonth);
    await assertNoCaseTwin(ctx, username);
    await throttleSignup(ctx, args.deviceId);

    // Both uniqueness checks live inside this one mutation on purpose. Convex
    // mutations are serializable, so a concurrent signup that would collide is
    // detected and retried by OCC — which is what makes a check-then-insert
    // actually safe here despite there being no unique constraint.
    // Reserved handles. See the note in `family.createChildAccount`: this is the
    // third of three paths that can claim a username, and a name reserved in only
    // some of them is not reserved.
    if (isReservedName(username) || (await isRetiredHandle(ctx, username))) {
      throw new Error(ERR_USERNAME_RESERVED);
    }
    // The display name too. Checked here against the CLIENT-SUPPLIED `args.name`
    // from the sign-up form, which is where it is chosen — the provider's own
    // name is only ever used as a prefill the user can edit, so refusing this is
    // refusing a choice, not refusing an Apple ID.
    if (args.name !== undefined && isReservedName(args.name)) {
      throw new Error(ERR_DISPLAY_NAME_RESERVED);
    }
    assertCleanName(username);
    assertCleanName(args.name);

    const taken = await ctx.db
      .query("users")
      .withIndex("by_username", (q) => q.eq("username", username))
      .first();
    if (taken) throw new Error("USERNAME_TAKEN");

    await assertIdentityNotBanned(ctx, args.provider, args.subject);
    await assertSignupNotBanned(ctx, { deviceSecret: args.deviceSecret });
    const claimed = await ctx.db
      .query("socialIdentities")
      .withIndex("by_provider_subject", (q) =>
        q.eq("provider", args.provider).eq("subject", args.subject),
      )
      .first();
    // Lost a race with another tab/device that just created this account. Sign
    // them into it rather than failing — the outcome they wanted either way.
    if (claimed) {
      const user = await ctx.db.get(claimed.userId);
      if (user) {
        return {
          status: "signedIn" as const,
          userId: user._id,
          username: user.username,
          name: user.name ?? user.username,
          accountType: user.accountType ?? "adult",
          token: await mintSession(ctx, user._id, args.deviceId, args.deviceSecret),
        };
      }
    }

    const now = Date.now();
    const name = args.name?.trim();
    const userId = await ctx.db.insert("users", {
      username,
      name: name && name.length > 0 ? name : username,
      searchName: searchNameOf(username, name && name.length > 0 ? name : username),
      // No password, ever, unless the user later sets one. See the sentinel.
      passwordHash: SOCIAL_ONLY_PASSWORD_SENTINEL,
      // Deliberately no recoveryKeyHash: the provider IS the recovery path, and
      // a 12-word phrase that resets a password this account does not have would
      // be theatre. `recovery_gate.dart` short-circuits for these accounts.
      email: args.email,
      createdAt: now,
      ...terms,
      ...age,
    });
    await syncProfile(ctx, userId);
    await markOnline(ctx, userId, { now });

    await ctx.db.insert("socialIdentities", {
      provider: args.provider,
      subject: args.subject,
      userId,
      email: args.email,
      isPrivateRelay: args.isPrivateRelay,
      emailVerified: args.emailVerified,
      createdAt: now,
      lastUsedAt: now,
      appleRefreshToken: args.appleRefreshToken,
      appleRefreshCheckedAt: args.appleRefreshToken !== undefined ? now : undefined,
    });

    return {
      status: "signedIn" as const,
      userId,
      username,
      name: name && name.length > 0 ? name : username,
      accountType: "adult",
      token: await mintSession(ctx, userId, args.deviceId, args.deviceSecret),
    };
  },
});

export const attachToExistingAccount = internalMutation({
  args: {
    deviceId: v.string(),
    // Per-install secret (64 hex chars) proving this really is the install
    // that owns `deviceId`; see `sessionCore.mintSession`. Optional so older
    // builds keep signing in.
    deviceSecret: v.optional(v.string()),
    username: v.string(),
    passwordHash: v.string(),
    provider: v.string(),
    subject: v.string(),
    email: v.optional(v.string()),
    isPrivateRelay: v.optional(v.boolean()),
    emailVerified: v.optional(v.boolean()),
    appleRefreshToken: v.optional(v.string()),
  },
  returns: authResultValidator,
  handler: async (ctx, args) => {
    const user = await ctx.db
      .query("users")
      .withIndex("by_username", (q) => q.eq("username", args.username.trim()))
      .first();
    if (!user) throw new Error("USER_NOT_FOUND");

    // Both guards BEFORE the password compare, mirroring auth.login exactly —
    // the stored sentinels must never be reachable by guessing.
    if (user.accountType === ACCOUNT_CHILD) throw new Error(ERR_MUST_PAIR);
    if (user.passwordHash === SOCIAL_ONLY_PASSWORD_SENTINEL) {
      // No password to prove ownership with. Sending them to `signIn` would
      // just bounce them back here, so say what is actually true.
      throw new Error(ERR_USE_SOCIAL);
    }

    const key = loginKey(user._id);
    await assertNotLocked(ctx, key);
    if (user.passwordHash !== args.passwordHash) {
      await noteFailure(ctx, key);
      throw new Error("WRONG_PASSWORD");
    }
    await clearFailures(ctx, key);

    await assertIdentityNotBanned(ctx, args.provider, args.subject);
    const claimed = await ctx.db
      .query("socialIdentities")
      .withIndex("by_provider_subject", (q) =>
        q.eq("provider", args.provider).eq("subject", args.subject),
      )
      .first();
    if (claimed && claimed.userId !== user._id) {
      throw new Error(ERR_LINKED_ELSEWHERE);
    }

    const now = Date.now();
    if (claimed) {
      // Already attached to this very account — treat as a plain sign-in rather
      // than an error. Re-tapping the button must not be punished.
      await ctx.db.patch(claimed._id, {
        lastUsedAt: now,
        ...(args.appleRefreshToken !== undefined
          ? { appleRefreshToken: args.appleRefreshToken, appleRefreshCheckedAt: now }
          : {}),
      });
    } else {
      const sameProvider = (
        await ctx.db
          .query("socialIdentities")
          .withIndex("by_user", (q) => q.eq("userId", user._id))
          .collect()
      ).some((r) => r.provider === args.provider);
      // One account, one identity per provider — otherwise a second Apple ID
      // silently becomes a co-owner of the account.
      if (sameProvider) throw new Error(ERR_ALREADY_LINKED);

      await ctx.db.insert("socialIdentities", {
        provider: args.provider,
        subject: args.subject,
        userId: user._id,
        email: args.email,
        isPrivateRelay: args.isPrivateRelay,
        emailVerified: args.emailVerified,
        createdAt: now,
        lastUsedAt: now,
        appleRefreshToken: args.appleRefreshToken,
        appleRefreshCheckedAt:
          args.appleRefreshToken !== undefined ? now : undefined,
      });
    }

    await markOnline(ctx, user._id, { now });
    return {
      status: "signedIn" as const,
      userId: user._id,
      username: user.username,
      name: user.name ?? user.username,
      accountType: user.accountType ?? "adult",
      token: await mintSession(ctx, user._id, args.deviceId, args.deviceSecret),
    };
  },
});

export const attachIdentity = internalMutation({
  args: {
    userId: v.id("users"),
    passwordHash: v.optional(v.string()),
    // A verified sign-in that must already be one of this account's.
    proofProvider: v.optional(v.string()),
    proofSubject: v.optional(v.string()),
    provider: v.string(),
    subject: v.string(),
    email: v.optional(v.string()),
    isPrivateRelay: v.optional(v.boolean()),
    emailVerified: v.optional(v.boolean()),
    appleRefreshToken: v.optional(v.string()),
    offerMerge: v.optional(v.boolean()),
  },
  returns: v.union(v.null(), mergeOfferValidator),
  handler: async (ctx, args) => {
    const user = await ctx.db.get(args.userId);
    if (!user) throw new Error("USER_NOT_FOUND");

    // BEFORE the password compare, mirroring auth.login and auth.setRecoveryKey.
    // Without this, guessing the child sentinel would let someone bolt an Apple
    // ID onto a child account and sign in as that child, bypassing pairing.
    if (user.accountType === ACCOUNT_CHILD) throw new Error(ERR_MUST_PAIR);

    const key = loginKey(user._id);
    await assertNotLocked(ctx, key);
    if (args.passwordHash !== undefined) {
      if (user.passwordHash !== args.passwordHash) {
        await noteFailure(ctx, key);
        throw new Error("WRONG_PASSWORD");
      }
    } else if (args.proofProvider !== undefined && args.proofSubject !== undefined) {
      const proof = await ctx.db
        .query("socialIdentities")
        .withIndex("by_provider_subject", (q) =>
          q.eq("provider", args.proofProvider!).eq("subject", args.proofSubject!),
        )
        .first();
      if (!proof || proof.userId !== user._id) {
        await noteFailure(ctx, key);
        throw new Error(ERR_PROOF_MISMATCH);
      }
    } else {
      throw new Error("WRONG_PASSWORD");
    }
    await clearFailures(ctx, key);

    await assertIdentityNotBanned(ctx, args.provider, args.subject);
    const existing = await ctx.db
      .query("socialIdentities")
      .withIndex("by_provider_subject", (q) =>
        q.eq("provider", args.provider).eq("subject", args.subject),
      )
      .first();
    if (existing && existing.userId !== args.userId && args.offerMerge === true) {
      // Same person, two accounts: offer to make them one. Null when they
      // cannot merge (child, staff, suspended), and then the error below.
      const offer = await offerMerge(ctx, user, existing.userId, args.provider);
      if (offer) return offer;
    }
    if (existing) {
      // Distinguished on purpose: "you already did this" is a no-op the UI can
      // ignore, whereas "this Apple ID belongs to a different account" needs a
      // real explanation and a different remedy.
      throw new Error(
        existing.userId === args.userId ? ERR_ALREADY_LINKED : ERR_LINKED_ELSEWHERE,
      );
    }

    const already = await ctx.db
      .query("socialIdentities")
      .withIndex("by_user", (q) => q.eq("userId", args.userId))
      .collect();
    if (already.some((r) => r.provider === args.provider)) {
      throw new Error(ERR_ALREADY_LINKED);
    }

    const now = Date.now();
    await ctx.db.insert("socialIdentities", {
      provider: args.provider,
      subject: args.subject,
      userId: args.userId,
      email: args.email,
      isPrivateRelay: args.isPrivateRelay,
      emailVerified: args.emailVerified,
      createdAt: now,
      lastUsedAt: now,
      appleRefreshToken: args.appleRefreshToken,
      appleRefreshCheckedAt: args.appleRefreshToken !== undefined ? now : undefined,
    });
    return null;
  },
});
