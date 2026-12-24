/**
 * The keys an account is found by in contact sync (docs/design/contact-sync.md):
 * a hash of each sign-in email its provider vouches for.
 *
 * Imports nothing from the write path, so `dbHooks.ts` can use it.
 */

/** Patches to `socialIdentities` that can change a key. A plain sign-in touches none. */
export const IDENTITY_EMAIL_FIELDS = [
  "email",
  "emailVerified",
  "isPrivateRelay",
  "userId",
] as const;

/**
 * One spelling per mailbox. MUST match `normalizeContactEmail` in
 * `lib/contacts/contact_key.dart`; the same vectors are pinned in both tests.
 * Gmail ignores dots and anything after a `+`, and googlemail.com is gmail.com.
 */
export function normalizeEmail(raw: string): string | null {
  const email = raw.trim().toLowerCase();
  const at = email.lastIndexOf("@");
  if (at <= 0 || at === email.length - 1 || /\s/.test(email)) return null;
  let local = email.slice(0, at);
  let domain = email.slice(at + 1);
  if (domain === "googlemail.com") domain = "gmail.com";
  if (domain === "gmail.com") local = local.split("+")[0].replace(/\./g, "");
  return local ? `${local}@${domain}` : null;
}

/** Hex SHA-256 of the prefixed, normalized email. Same as the app's `contactKey`. */
export async function contactKey(email: string): Promise<string | null> {
  const normalized = normalizeEmail(email);
  if (!normalized) return null;
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(`mh-contact:${normalized}`),
  );
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/**
 * May this identity's email name its owner to other people?
 *
 * Only when the provider checked it, or a stranger could sign up with your
 * address and appear in your friends' contacts under your name. Rows older
 * than `emailVerified` count when the provider itself runs the mailbox check:
 * Apple always does, Google does for its own domain.
 */
export function isUsableEmail(row: any): boolean {
  if (typeof row.email !== "string" || row.isPrivateRelay === true) return false;
  if (row.emailVerified !== undefined) return row.emailVerified === true;
  return row.provider === "apple" || /@(gmail|googlemail)\.com$/i.test(row.email.trim());
}

/** Writes [userId]'s keys. The caller has decided they are opted in. */
export async function writeContactKeys(db: any, userId: any, existing: any[]): Promise<number> {
  const identities = await db
    .query("socialIdentities")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .take(10);
  const keys = new Set<string>();
  for (const row of identities) {
    if (!isUsableEmail(row)) continue;
    const key = await contactKey(row.email);
    if (key) keys.add(key);
  }
  const want: (string | undefined)[] = keys.size > 0 ? [...keys] : [undefined];
  for (const row of existing) {
    const i = want.indexOf(row.key);
    if (i >= 0) want.splice(i, 1);
    else await db.delete(row._id);
  }
  for (const key of want) await db.insert("contactKeys", { userId, key });
  return keys.size;
}

export async function contactKeyRows(db: any, userId: any): Promise<any[]> {
  return await db
    .query("contactKeys")
    .withIndex("by_user", (q: any) => q.eq("userId", userId))
    .take(10);
}

/** The hook's half: a no-op (one empty index read) for anyone not opted in. */
export async function refreshContactKeys(db: any, userId: any): Promise<void> {
  const existing = await contactKeyRows(db, userId);
  if (existing.length > 0) await writeContactKeys(db, userId, existing);
}
