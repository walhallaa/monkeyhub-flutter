# Contact sync

Optional. Shows which people in the phone's address book are on MonkeyHub, under
the name the phone has for them, with their @username. Built 2026-12-25.

## Rules

- **Off until turned on**, on the Contacts page (Discover, or settings search).
- **Mutual.** Both people must have it on. Turning it on also makes you findable
  by anybody who has your sign-in email saved; the page says so.
- **Matching is by email** (decided 2026-12-25): the app has no phone numbers,
  and verifying them costs an SMS per person. Only an email the sign-in provider
  verified counts, never one that was typed.
- **Misses:** password-only accounts, Apple's Hide My Email, contacts saved with
  a phone number only. They stay under Invite. An account with no usable email
  can find others but not be found (`findable: false`, and the page says it).
- **Children** are neither matched nor findable, and do not see the row.
- Blocked either way, suspended, age-restricted, deleting and system accounts
  never match.
- Off anywhere is off everywhere: other devices follow on their next match.
- iOS, Android and macOS (`Caps.deviceContacts`). No row elsewhere.

## Privacy

- Leaves the device: SHA-256 of each normalized email, up to 2,000. Not names,
  not numbers. The server compares them and stores none of them.
- Stored on the server: one hash per sign-in email of people who turned it on
  (`contactKeys`).
- Stored on the device: which accounts matched, in the account's cache folder,
  deleted at sign-out. Contact names are re-read from the system each time.
- A hash is not anonymity: somebody who already knows an email can hash it. So
  matching needs you to share too, and is capped at 16 calls of 500 a day.

`normalizeContactEmail` (`lib/contacts/contact_key.dart`) and `normalizeEmail`
(`backend/convex/contactKeysCore.ts`) must agree. Both tests pin the same vectors.

## Cost (R1, R14)

| Action | Reads | Writes | Re-runs per recipient | Idle |
|---|---|---|---|---|
| Never turned on | 0 | 0 | 0 | 0 |
| Turn on | user, identities, own keys, rate bucket | 1 per sign-in email (1 to 2) + bucket | 0 | 0 |
| Turn off | own keys, bucket | the same rows + bucket | 0 | 0 |
| `contacts:match`, per 500 emails | own keys, user, bucket, 1 index lookup per email; 3 per match (user, blocks both ways) | bucket | 0 | 0 |
| Open the page, search | 0 | 0 | 0 | 0 |
| Sign-in email added or removed | own keys | only if sharing | 0 | 0 |

`match` runs when the address book's emails changed, or when the last answer is
over a day old and a people screen is opened. No subscription, no cron, nothing
at launch. Friendship is not asked for: the app holds its own friends and
requests (`relatedUser`).

Growth: `contactKeys` is bounded by its parent (one row per sign-in email) and
cascades with the account.

## Search

In memory. Every word must appear in the contact name, account name or
@username, in any order, ignoring case and accents ("yil zey" finds "Zeynep
Yılmaz"). Used by the Contacts page, the friends list and people search, where
contacts appear before the server answers and are not listed twice.

## Before it ships

- Deploy the backend before the app build.
- The contacts permission is native, so it needs a new build on all three.
- Declare contacts access (emails, hashed, optional) in Play's Data safety form
  and App Store privacy answers.
