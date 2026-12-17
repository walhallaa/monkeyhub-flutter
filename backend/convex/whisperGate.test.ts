import { describe, expect, test } from "vitest";

// Vite inlines every module's text at transform time, so no node:fs is needed.
const RAW: Record<string, string> = (import.meta as any).glob(
  ["./*.ts", "./**/*.ts", "!./_generated/**"],
  { query: "?raw", import: "default", eager: true },
);

/**
 * The whisper gate's coverage test (docs/design/whispers.html 6.3).
 *
 * A whisper is hidden by ONE pure function, `whisperCore.canSeeMessage`, that
 * every reader of messages must call. A reader that forgets it is the one way
 * this feature fails badly, so the rule is a test: every top-level declaration
 * outside the `internal*` builders that reads the `messages` table
 * (`query("messages")`) or fetches a message by id (`db.get(<message id>)`) must
 * either mention `canSeeMessage` or sit on [ALLOW] with a written reason.
 * Adding a reader fails CI until somebody decides which it is.
 */

/** `file:declaration` -> why it may read messages without the gate. */
const ALLOW: Record<string, string> = {
  // Authors only: the caller must BE the author, which is stronger than the gate.
  "messages.ts:deleteMessage": "author-only (userId === msg.userId)",
  "messages.ts:deleteMany": "author-only (userId === msg.userId)",
  "messages.ts:editMessage": "author-only (userId === msg.userId)",
  "messages.ts:updateLiveLocation": "author-only; whispers cannot be live shares",
  "messages.ts:stopLiveLocation": "author-only; whispers cannot be live shares",
  // Room-level, not per viewer.
  "messages.ts:newestPublicMessage": "builds the ROOM's preview: skips whispers by construction",
  "messages.ts:send": "idempotency probe by (room, author, clientId): the caller's own row",
  "messages.ts:resolveReadSeq": "returns a seq number only; whispers have none",
  "messages.ts:removeMessageImmediate": "deletion core (callers are author/system); reads children to tombstone them",
  // Tabs and counts: whispers have no bucket or link flag, so are outside every index range.
  "bookmarks.ts:unsave": "deletes only the caller's own bookmark row; returns nothing",
  "reactions.ts:removeReaction": "deletes only the caller's own reaction row; returns nothing",
  "contentCounts.ts:countRoom": "internal counting helper (tab counts: whispers have no bucket)",
  "interactions.ts:create": "reads the message sendCore just wrote for the caller",
  "matches.ts:startTurns": "game creator's own card",
  "roomContent.ts:listBucket": "rows pass through visibleToReader, which calls canSeeMessage",
  "roomContent.ts:listLinks": "rows pass through visibleToReader, which calls canSeeMessage",
  "e2eeSend.ts:sendEncrypted": "idempotency probe by (room, author, clientId): the caller's own row",
  "e2eeSend.ts:editEncrypted": "author-only",
  "matches.ts:create": "game card insert; reads its own message",
};

/** Whole files that work on every row: deletion, retention, merge, migrations. */
const ALLOW_FILE = [
  /^deletionSteps\//,
  /^deletionCore\.ts$/,
  /^deletionPlans?\.ts$/,
  /^retention\.ts$/,
  /^accountMerge/,
  /^migrations\.ts$/,
  /^designSamples\.ts$/,
  /^roomCleanup\.ts$/,
  /^whisperCore\.ts$/,
  /^vanishCore\.ts$/, // room burn jobs: delete rows, read nothing out
  /^vanish\.ts$/, // burn jobs
  /^userDerived/,
  /^fileBackfill/,
];

function declarations(src: string): { name: string; body: string }[] {
  const starts: { name: string; at: number }[] = [];
  const re = /^(?:export\s+)?(?:async\s+)?(?:const|function)\s+([A-Za-z0-9_]+)/gm;
  for (const m of src.matchAll(re)) starts.push({ name: m[1], at: m.index! });
  return starts.map((s, i) => ({
    name: s.name,
    body: src.slice(s.at, i + 1 < starts.length ? starts[i + 1].at : src.length),
  }));
}

const READS_MESSAGES = /\.query\(\s*"messages"\s*\)/;
const GETS_MESSAGE = /db\.get\(\s*(?:args\.)?(?:messageId|replyToId|rootId|msgId|parentId|r\.messageId|row\.messageId)\s*(?:as any)?\s*\)/;
const INTERNAL = /=\s*(?:internalQuery|internalMutation|internalAction)\s*\(/;

describe("whisper gate coverage", () => {
  test("every reader of messages calls canSeeMessage or is allowlisted", () => {
    expect(Object.keys(RAW).length).toBeGreaterThan(50);
    const offenders: string[] = [];
    const used = new Set<string>();
    for (const [rawPath, src] of Object.entries(RAW)) {
      const path = rawPath.replace(/^\.\//, "");
      if (path.endsWith(".test.ts") || path.includes("testUtils")) continue;
      if (ALLOW_FILE.some((re) => re.test(path))) continue;
      for (const d of declarations(src)) {
        if (INTERNAL.test(d.body.slice(0, 200))) continue;
        if (!READS_MESSAGES.test(d.body) && !(path === "messages.ts" && GETS_MESSAGE.test(d.body))) {
          // `db.get` of a message id is only checked where it is unambiguous:
          // the files that own message reads.
          if (!GETS_MESSAGE.test(d.body) || !/messages|pins|bookmarks|reactions|interactions|mentions|moderationCore|e2eeSend/.test(path)) {
            continue;
          }
        }
        if (d.body.includes("canSeeMessage") || d.body.includes("interactionVisibleTo")) continue;
        const key = `${path}:${d.name}`;
        if (ALLOW[key]) {
          used.add(key);
          continue;
        }
        offenders.push(key);
      }
    }
    expect(
      offenders,
      "These read messages without the whisper gate. Call canSeeMessage(viewerId, msg) " +
        "(whisperCore.ts), or add the declaration to ALLOW in whisperGate.test.ts with the reason:\n" +
        offenders.map((o) => `  ${o}`).join("\n"),
    ).toEqual([]);
    const stale = Object.keys(ALLOW).filter((k) => !used.has(k));
    expect(stale, "ALLOW entries that no longer match a reader:\n" + stale.join("\n")).toEqual([]);
  });
});
