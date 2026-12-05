/**
 * Account merge: the start transaction and the `mergeUser` plan
 * (docs/design/account-merge.md).
 *
 * A merge is a `deletions` job of kind `mergeUser` whose target is the SOURCE
 * account and whose `args.into` is the survivor. It reuses the deletion
 * engine's runner, budgets, retries and staff alerts. The plan:
 *
 *   tier 0     collect   the source's rooms (memberships and rooms its messages
 *                        are in, kept on the job for every later pass), DM
 *                        renames, and the DM folds (`args.folds`)
 *   tier 20    foldMessages  absorbed rooms' messages into the kept rooms,
 *                        with fresh seqs above the kept room's `lastSeq`
 *   tier 30    walks     fields with no index (`MERGE_RULES` rule `walk`)
 *   tier 45    fold:*    every room rule, for each fold
 *   tier 45    mlsFold   the folded room's E2EE groups move to the kept room, retired
 *   tier 48    custom    identities, fileRefs, reports, folders, e2ee
 *   tier 50    user:*    every user rule
 *   tier 1000  finish    a pass that fixed anything runs the plan again; a
 *                        clean pass finalizes the folds, re-syncs the
 *                        survivor's profile and deletes the source row
 *
 * Every step is idempotent and re-queries its range; each row it repairs counts
 * as a `fix` (`Budget.fix`). A whole pass with zero fixes is the proof that
 * nothing points at the source or an absorbed room any more.
 */
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import type { MutationCtx } from "./_generated/server";
import { MERGE_RULES, type MergeRule, type WalkName } from "./accountMergeRules";
import { LAUNCH_GIFT } from "./catalog";
import { retireUserE2ee } from "./e2eeCore";
import {
  Budget,
  cursorOf,
  enqueueDeletion,
  getLiveUser,
  isTombstoned,
  pageAfter,
  tuning,
  type Job,
  type Step,
} from "./deletionCore";
import { releaseFile, transferFile } from "./files";
import { clearPresence } from "./presenceCore";
import { syncProfile, tombstoneProfile } from "./profilesCore";
import { mergeTally } from "./recordBook";
import { ROLE_ADMIN, ROLE_MEMBER, ROLE_OWNER } from "./roomAdmin";
import { decrementRoomCount, incrementRoomCount } from "./roomCounts";
import schema from "./schema";
import { refKey, schemaRefs, type SchemaRef } from "./schemaRefs";
import { FIRST_TX_SESSIONS } from "./deletionCore";
import { isModerationStaff, isSystemAccount } from "./systemAccount";
import { searchNameOf } from "./userSearch";
import { deleteFriendshipRow } from "./users";

/** Passes before a merge that keeps finding rows gives up (job `failed`). */
export const MAX_MERGE_PASSES = 4;
/** Rooms kept on the job for the walks; beyond this the job fails loudly. */
export const MAX_SCOPE_ROOMS = 5000;
/** Folders per account (`chatFolders.MAX_FOLDERS`). */
const MAX_FOLDERS = 10;

export const ERR_MERGE_SAME = "MERGE_SAME_ACCOUNT";
export const ERR_MERGE_REFUSED = "MERGE_REFUSED";

const REFS = new Map<string, SchemaRef>(
  schemaRefs(schema as any).map((r) => [refKey(r), r]),
);

/** The fields of `table`'s `index`, in order. */
export function indexFields(table: string, index: string): string[] {
  const def = (schema as any).tables[table];
  const found = (def?.indexes ?? []).find((i: any) => i.indexDescriptor === index);
  if (!found) throw new Error(`NO_INDEX ${table}.${index}`);
  return found.fields;
}

/** Convex's order for the values an index field can hold (undefined lowest). */
function cmp(a: any, b: any): number {
  if (a === b) return 0;
  if (a === undefined) return -1;
  if (b === undefined) return 1;
  if (typeof a !== typeof b) return typeof a < typeof b ? -1 : 1;
  return a < b ? -1 : 1;
}

/**
 * The next up to `n` rows of `eq(field, value)` on `index`, after `cursor`
 * (null: from the start), for walks whose rows stay in range. Convex only lets
 * a range continue on the index's NEXT field (`_creationTime` only after all
 * of them), so the cursor is that field's value plus the row id, and rows that
 * tie on it are stepped over by identity, like `deletionCore.pageAfter`.
 */
export async function pageIndex(
  ctx: MutationCtx,
  table: string,
  index: string,
  value: any,
  cursor: string | null,
  n: number,
): Promise<any[]> {
  const fields = indexFields(table, index);
  const next = fields.length > 1 ? fields[1] : "_creationTime";
  const c: { v?: any; id: string } | null = cursor ? JSON.parse(cursor) : null;
  let limit = n + (c ? 1 : 0);
  for (;;) {
    const rows: any[] = await ctx.db
      .query(table as any)
      .withIndex(index as any, (q: any) => {
        const r = q.eq(fields[0], value);
        return c && c.v !== undefined ? r.gte(next, c.v) : r;
      })
      .take(limit);
    let fresh = rows;
    if (c) {
      const at = rows.findIndex((r) => r._id === c.id);
      fresh = at >= 0 ? rows.slice(at + 1) : rows.filter((r) => cmp(r[next], c.v) > 0);
    }
    if (fresh.length >= n || rows.length < limit) return fresh.slice(0, n);
    limit *= 2;
  }
}

/** The cursor `pageIndex` resumes after `row`. */
export function indexCursor(table: string, index: string, row: any): string {
  const fields = indexFields(table, index);
  const next = fields.length > 1 ? fields[1] : "_creationTime";
  return JSON.stringify({ v: row[next], id: row._id });
}

type MergeArgs = {
  into: string;
  pass: number;
  passFixes?: number;
  passKeys?: string[];
  /** Rooms the source is or was in (walk scope), collected in pass 1. */
  rooms?: string[];
  /** Absorbed room -> kept room. */
  folds?: { from: string; to: string }[];
  reason?: string;
};

async function argsOf(ctx: MutationCtx, job: Job): Promise<MergeArgs> {
  const fresh = await ctx.db.get(job._id);
  return (fresh?.args ?? job.args) as MergeArgs;
}

async function patchArgs(
  ctx: MutationCtx,
  job: Job,
  change: (a: MergeArgs) => MergeArgs,
): Promise<void> {
  const a = await argsOf(ctx, job);
  await ctx.db.patch(job._id, { args: change(a) });
}

// ── Paths ───────────────────────────────────────────────────────────────────

/** `node` with every id equal to `from` at `segs` replaced by `to`. */
function replaceAt(node: any, segs: string[], from: string, to: string): any {
  if (segs.length === 0) return node === from ? to : node;
  if (node === null || typeof node !== "object") return node;
  const seg = segs[0];
  const isArray = seg.endsWith("[]");
  const key = isArray ? seg.slice(0, -2) : seg;
  const child = node[key];
  if (child === undefined) return node;
  let next: any;
  if (isArray) {
    if (!Array.isArray(child)) return node;
    next = child.map((el: any) => replaceAt(el, segs.slice(1), from, to));
    // A plain id list (`watchers[]`) may now hold the survivor twice.
    if (segs.length === 1) next = [...new Set(next)];
  } else {
    next = replaceAt(child, segs.slice(1), from, to);
  }
  if (JSON.stringify(next) === JSON.stringify(child)) return node;
  return { ...node, [key]: next };
}

/**
 * The patch that moves every `from` to `to` in `paths` of `row` (top-level
 * fields only, as Convex patches), or null when nothing in it names `from`.
 */
export function rewritePatch(
  row: any,
  paths: string[],
  from: string,
  to: string,
): Record<string, any> | null {
  let doc = row;
  for (const p of paths) doc = replaceAt(doc, p.split("."), from, to);
  if (doc === row) return null;
  const patch: Record<string, any> = {};
  for (const k of Object.keys(doc)) {
    if (k.startsWith("_")) continue;
    if (JSON.stringify(doc[k]) !== JSON.stringify(row[k])) patch[k] = doc[k];
  }
  return Object.keys(patch).length > 0 ? patch : null;
}

/** `MERGE_RULES` paths of `table` that the `walk` step covers. */
export function walkPaths(table: string, walk: WalkName): string[] {
  const out: string[] = [];
  for (const [key, rule] of Object.entries(MERGE_RULES)) {
    if (rule.rule !== "walk" || rule.walk !== walk) continue;
    const ref = REFS.get(key);
    if (ref && ref.table === table) out.push(ref.path);
  }
  return out;
}

// ── Row helpers ─────────────────────────────────────────────────────────────

const ROLE_RANK: Record<string, number> = { [ROLE_OWNER]: 3, [ROLE_ADMIN]: 2, [ROLE_MEMBER]: 1 };

/** Deletes a row the way its table needs (requests' messages, room counts). */
async function deleteRow(ctx: MutationCtx, table: string, row: any): Promise<void> {
  if (table === "friendships") {
    await deleteFriendshipRow(ctx, row);
    return;
  }
  if (table === "roomMembers") {
    const room = await ctx.db.get(row.roomId as Id<"rooms">);
    if (room && room.memberCount > 0) {
      await ctx.db.patch(room._id, { memberCount: room.memberCount - 1 });
    }
    await decrementRoomCount(ctx, row.userId);
  }
  await ctx.db.delete(row._id);
}

type MoveInfo = { kind: "user" | "room"; key: string; path: string; from: string; to: string };

/** What a moved row changes beyond itself. */
async function afterMove(ctx: MutationCtx, table: string, row: any, info: MoveInfo) {
  if (table !== "roomMembers") return;
  if (info.kind === "user") {
    // The source's own count row is dropped by its rule; only the survivor's moves.
    await incrementRoomCount(ctx, info.to);
  } else {
    const kept = await ctx.db.get(info.to as Id<"rooms">);
    if (kept) await ctx.db.patch(kept._id, { memberCount: kept.memberCount + 1 });
  }
}

type Resolver = (ctx: MutationCtx, moving: any, twin: any, info: MoveInfo, table: string) => Promise<void>;

const later = (a?: string, b?: string) => ((a ?? "") >= (b ?? "") ? a : b);

/**
 * How two rows that would collide become one. Each leaves `moving` out of the
 * `from` range (deleted, or moved after the twin was deleted).
 */
export const COMBINES: Record<string, Resolver> = {
  keepTo: (ctx, moving, _twin, _info, table) => deleteRow(ctx, table, moving),

  friendship: async (ctx, moving, twin, info) => {
    // An accepted friendship beats a pending request either way round.
    if (moving.status === "accepted" && twin.status !== "accepted") {
      await deleteFriendshipRow(ctx, twin);
      await ctx.db.patch(moving._id, { [info.path]: info.to });
    } else {
      await deleteFriendshipRow(ctx, moving);
    }
  },

  membership: async (ctx, moving, twin) => {
    if ((ROLE_RANK[moving.role] ?? 0) > (ROLE_RANK[twin.role] ?? 0)) {
      await ctx.db.patch(twin._id, { role: moving.role });
    }
    await deleteRow(ctx, "roomMembers", moving);
  },

  gameRecord: async (ctx, moving, twin) => {
    const tally = mergeTally(twin, moving);
    const newer = later(moving.lastSolvedDayKey, twin.lastSolvedDayKey) === moving.lastSolvedDayKey
      ? moving
      : twin;
    await ctx.db.patch(twin._id, {
      best: tally.best,
      dayKey: tally.dayKey,
      achievedAt: tally.achievedAt,
      solves: tally.solves,
      streak: newer.streak,
      lastSolvedDayKey: newer.lastSolvedDayKey,
      bestStreak: Math.max(moving.bestStreak ?? 0, twin.bestStreak ?? 0) || undefined,
    });
    await ctx.db.delete(moving._id);
  },

  gameYear: async (ctx, moving, twin) => {
    const tally = mergeTally(twin, moving);
    const newer = moving.lastSolvedDayKey > twin.lastSolvedDayKey ? moving : twin;
    await ctx.db.patch(twin._id, {
      best: tally.best,
      dayKey: tally.dayKey,
      achievedAt: tally.achievedAt,
      solves: tally.solves,
      firstSolvedDayKey:
        moving.firstSolvedDayKey < twin.firstSolvedDayKey ? moving.firstSolvedDayKey : twin.firstSolvedDayKey,
      firstRun: Math.min(moving.firstRun, twin.firstRun),
      lastSolvedDayKey: newer.lastSolvedDayKey,
      streak: newer.streak,
      bestStreak: Math.max(moving.bestStreak, twin.bestStreak),
    });
    await ctx.db.delete(moving._id);
  },

  /**
   * One person, one set of freebies (design doc, "Bananas"): bought and earned
   * bananas add up; a launch gift both wallets received is taken back once
   * (never below zero, logged as `mergeGiftClawback`); first-pick and
   * first-pack flags stay used once either used them; owned unlocks are kept.
   * The source's ledger rows move with `bananaLedger.userId`, so the ledger
   * still sums to the balance.
   */
  wallet: async (ctx, moving, twin, info) => {
    const both = moving.launchGiftAt !== undefined && twin.launchGiftAt !== undefined;
    const sum = (twin.balance ?? 0) + (moving.balance ?? 0);
    const clawback = both ? Math.min(LAUNCH_GIFT, sum) : 0;
    const union = (a?: string[], b?: string[]) =>
      a || b ? [...new Set([...(a ?? []), ...(b ?? [])])] : undefined;
    const minDefined = (a?: number, b?: number) =>
      a === undefined ? b : b === undefined ? a : Math.min(a, b);
    await ctx.db.patch(twin._id, {
      balance: sum - clawback,
      owned: union(twin.owned, moving.owned),
      recentTx: union(twin.recentTx, moving.recentTx)?.slice(-50),
      totalAds: (twin.totalAds ?? 0) + (moving.totalAds ?? 0) || undefined,
      firstPickUsed: twin.firstPickUsed || moving.firstPickUsed || undefined,
      firstPackUsed: twin.firstPackUsed || moving.firstPackUsed || undefined,
      launchGiftAt: minDefined(twin.launchGiftAt, moving.launchGiftAt),
      updatedAt: Date.now(),
    });
    if (clawback > 0) {
      await ctx.db.insert("bananaLedger", {
        userId: info.to as Id<"users">,
        kind: "mergeGiftClawback",
        amount: -clawback,
        item: "launchGift",
        at: Date.now(),
      });
    }
    await ctx.db.delete(moving._id);
  },

  uploadUsage: async (ctx, moving, twin) => {
    const sameDay = moving.dayStart === twin.dayStart;
    await ctx.db.patch(twin._id, {
      totalBytes: twin.totalBytes + moving.totalBytes,
      soloBytes: twin.soloBytes + moving.soloBytes,
      dayStart: Math.max(twin.dayStart, moving.dayStart),
      dayBytes: sameDay
        ? twin.dayBytes + moving.dayBytes
        : twin.dayStart > moving.dayStart ? twin.dayBytes : moving.dayBytes,
    });
    await ctx.db.delete(moving._id);
  },

  expressions: async (ctx, moving, twin) => {
    const key = (e: any) => JSON.stringify(e);
    const merge = (a: any[] = [], b: any[] = [], cap: number) => {
      const seen = new Set<string>();
      const out: any[] = [];
      for (const e of [...a, ...b]) {
        if (seen.has(key(e))) continue;
        seen.add(key(e));
        out.push(e);
      }
      return out.slice(0, cap);
    };
    await ctx.db.patch(twin._id, {
      // The survivor's own recents stay first; caps are the larger list's.
      recents: merge(twin.recents, moving.recents, Math.max(twin.recents.length, moving.recents.length, 1)),
      favorites: merge(twin.favorites, moving.favorites, 1000),
      installedPackIds:
        twin.installedPackIds || moving.installedPackIds
          ? [...new Set([...(twin.installedPackIds ?? []), ...(moving.installedPackIds ?? [])])]
          : undefined,
      updatedAt: Date.now(),
    });
    await ctx.db.delete(moving._id);
  },

  contentCounts: async (ctx, moving, twin) => {
    const patch: Record<string, any> = {};
    for (const [k, v] of Object.entries(moving)) {
      if (k.startsWith("_") || k === "roomId") continue;
      if (typeof v === "number") patch[k] = (twin[k] ?? 0) + v;
      else if (k === "tooLarge") patch[k] = twin[k] === true || v === true ? true : undefined;
    }
    await ctx.db.patch(twin._id, patch);
    await ctx.db.delete(moving._id);
  },
};

// ── Generic rule steps ──────────────────────────────────────────────────────

/** The [from, to] pairs a rule runs for: the accounts, or every fold. */
async function pairsFor(ctx: MutationCtx, job: Job, kind: "user" | "room") {
  const a = await argsOf(ctx, job);
  if (kind === "user") return [{ from: job.targetId, to: a.into }];
  return a.folds ?? [];
}

/** The step for one `repoint` / `unique` / `drop` rule. */
export function ruleStep(key: string, rule: MergeRule, kind: "user" | "room"): Step {
  const ref = REFS.get(key);
  if (!ref) throw new Error(`MERGE_RULE_NOT_IN_SCHEMA ${key}`);
  if (rule.rule !== "repoint" && rule.rule !== "unique" && rule.rule !== "drop") {
    throw new Error(`NOT_A_RULE_STEP ${key}`);
  }
  const table = ref.table as any;
  const path = ref.path;
  const twinFields = rule.rule === "unique" ? indexFields(ref.table, rule.twin) : [];
  const resolve = rule.rule === "unique" ? COMBINES[rule.resolve] : undefined;
  if (rule.rule === "unique" && !resolve) throw new Error(`NO_COMBINE ${rule.resolve}`);
  const pair = rule.rule !== "drop" ? (rule.pair ?? []) : [];

  return {
    id: `${kind === "user" ? "user" : "fold"}:${key}`,
    tier: kind === "user" ? 50 : 45,
    async run(ctx, job, b) {
      for (const { from, to } of await pairsFor(ctx, job, kind)) {
        const info: MoveInfo = { kind, key, path, from, to };
        const seen = new Set<string>();
        for (;;) {
          if (b.spent()) return { done: false };
          const rows: any[] = await ctx.db
            .query(table)
            .withIndex(rule.index, (q: any) => q.eq(path, from))
            .take(tuning.pageRows);
          b.read(Math.max(rows.length, 1));
          if (rows.length === 0) break;
          const fresh = rows.filter((r) => !seen.has(r._id));
          if (fresh.length === 0) throw new Error(`STUCK merge ${key}`);
          for (const row of fresh) {
            if (b.spent()) return { done: false };
            seen.add(row._id);
            b.fix(key);
            b.write();
            // A link between the two accounts would point at itself.
            if (pair.some((p) => row[p] === to || row[p] === from)) {
              await deleteRow(ctx, ref.table, row);
              continue;
            }
            if (rule.rule === "drop") {
              await deleteRow(ctx, ref.table, row);
              continue;
            }
            if (rule.rule === "unique") {
              const twin = await ctx.db
                .query(table)
                .withIndex(rule.twin, (q: any) => {
                  let r = q;
                  for (const f of twinFields) r = r.eq(f, f === path ? to : row[f]);
                  return r;
                })
                .first();
              b.read();
              if (twin && twin._id !== row._id) {
                await resolve!(ctx, row, twin, info, ref.table);
                continue;
              }
            }
            await ctx.db.patch(row._id, { [path]: to });
            await afterMove(ctx, ref.table, row, info);
          }
          if (rows.length < tuning.pageRows) break;
        }
      }
      return { done: true };
    },
  };
}

// ── Collect: rooms, DM renames and folds ────────────────────────────────────

/** Parsed DM key, or null for a group's name. */
export function parseDm(name: string):
  | { kind: "self"; a: string }
  | { kind: "regular" | "secret"; a: string; b: string; legacy: boolean }
  | null {
  const parts = name.split(":");
  if (parts[0] !== "dm") return null;
  if (parts.length === 3 && parts[1] === "self") return { kind: "self", a: parts[2] };
  if (parts.length === 4 && (parts[1] === "regular" || parts[1] === "secret")) {
    return { kind: parts[1], a: parts[2], b: parts[3], legacy: false };
  }
  if (parts.length === 3) return { kind: "regular", a: parts[1], b: parts[2], legacy: true };
  return null;
}

/** The DM key `room` should have once `from` is `to`, or null if unaffected. */
export function renamedDm(name: string, from: string, to: string): string | null {
  const dm = parseDm(name);
  if (!dm) return null;
  if (dm.kind === "self") return dm.a === from ? `dm:self:${to}` : null;
  if (dm.a !== from && dm.b !== from) return null;
  const other = dm.a === from ? dm.b : dm.a;
  // A DM between the two accounts becomes the survivor's Saved Messages.
  if (other === to) return `dm:self:${to}`;
  const [x, y] = [to, other].sort();
  return `dm:${dm.kind}:${x}:${y}`;
}

async function roomByName(ctx: MutationCtx, name: string) {
  return await ctx.db
    .query("rooms")
    .withIndex("by_name", (q) => q.eq("name", name))
    .first();
}

/**
 * Rename the source's DM to the survivor's key, or, when the survivor already
 * has that DM, fold the smaller of the two into the larger. Returns a fold or
 * null. Each rename is a fix.
 */
async function planDm(
  ctx: MutationCtx,
  room: any,
  from: string,
  to: string,
  b: Budget,
): Promise<{ from: string; to: string } | null> {
  const target = renamedDm(room.name, from, to);
  if (!target) return null;
  let existing = await roomByName(ctx, target);
  const dm = parseDm(target);
  if (!existing && dm && dm.kind === "regular") {
    existing = await roomByName(ctx, `dm:${dm.a}:${dm.b}`);
  }
  b.read(2);
  if (existing && existing._id === room._id) return null;
  b.fix("rooms.name");
  b.write();
  if (!existing || isTombstoned(existing)) {
    await ctx.db.patch(room._id, { name: target });
    return null;
  }
  // The room with more history is kept; on a tie, the older one.
  const keepRoom =
    (room.lastSeq ?? 0) > (existing.lastSeq ?? 0) ||
    ((room.lastSeq ?? 0) === (existing.lastSeq ?? 0) && room._creationTime < existing._creationTime);
  const kept = keepRoom ? room : existing;
  const absorbed = keepRoom ? existing : room;
  // Out of every DM lookup first, so the kept room can take the key.
  await ctx.db.patch(absorbed._id, { name: `merged:${absorbed._id}` });
  if (kept.name !== target) await ctx.db.patch(kept._id, { name: target });
  return { from: absorbed._id, to: kept._id };
}

const collectStep: Step = {
  id: "collect",
  tier: 0,
  /**
   * Phase "m": the source's memberships (rows stay in range: cursor). Each room
   * joins the walk scope; a DM is renamed or folded. Phase "s": rooms the
   * source's messages are in (rooms it has left). Both re-run each pass; the
   * scope only grows.
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const from = job.targetId;
    const to = a.into;
    const fromId = ctx.db.normalizeId("users", from);
    if (!fromId) return { done: true };
    const c: { ph: string; c: string | null } = job.cursor ? JSON.parse(job.cursor) : { ph: "m", c: null };
    const rooms = new Set(a.rooms ?? []);
    const folds = [...(a.folds ?? [])];
    const save = async () => {
      if (rooms.size > MAX_SCOPE_ROOMS) throw new Error(`MERGE_SCOPE_TOO_BIG rooms=${rooms.size}`);
      await patchArgs(ctx, job, (x) => ({ ...x, rooms: [...rooms], folds }));
      b.write();
    };

    if (c.ph === "m") {
      for (;;) {
        if (b.spent()) {
          await save();
          return { done: false, cursor: JSON.stringify(c) };
        }
        const rows = await pageAfter(
          (t, k) =>
            ctx.db
              .query("roomMembers")
              .withIndex("by_user", (q) => q.eq("userId", fromId).gte("_creationTime", t))
              .take(k),
          c.c,
          tuning.pageRows,
        );
        b.read(Math.max(rows.length, 1));
        if (rows.length === 0) break;
        for (const m of rows) {
          rooms.add(m.roomId);
          const room = await ctx.db.get(m.roomId);
          b.read();
          if (room && !isTombstoned(room)) {
            const fold = await planDm(ctx, room, from, to, b);
            if (fold && !folds.some((f) => f.from === fold.from)) {
              folds.push(fold);
              rooms.add(fold.to);
            }
          }
          c.c = cursorOf(m);
        }
      }
      c.ph = "s";
      c.c = null;
    }

    // Distinct rooms of the source's messages: hop to the end of each room's
    // run rather than reading every message (`by_user` is not by room, so this
    // is a page walk; cheap next to the moves that follow).
    for (;;) {
      if (b.spent()) {
        await save();
        return { done: false, cursor: JSON.stringify(c) };
      }
      const rows = await pageAfter(
        (t, k) =>
          ctx.db
            .query("messages")
            .withIndex("by_user", (q) => q.eq("userId", fromId).gte("_creationTime", t))
            .take(k),
        c.c,
        tuning.pageRows,
      );
      b.read(Math.max(rows.length, 1));
      if (rows.length === 0) break;
      for (const m of rows) {
        rooms.add(m.roomId);
        c.c = cursorOf(m);
      }
    }
    await save();
    return { done: true };
  },
};

// ── Fold messages ───────────────────────────────────────────────────────────

const foldMessagesStep: Step = {
  id: "foldMessages",
  tier: 20,
  /**
   * Oldest first, so the appended seqs keep send order. Moved rows leave the
   * absorbed range, so there is no cursor. The kept room's `lastSeq` is written
   * with every page so a crash never hands out a seq twice.
   */
  async run(ctx, job, b) {
    for (const { from, to } of await pairsFor(ctx, job, "room")) {
      const fromId = ctx.db.normalizeId("rooms", from);
      const toId = ctx.db.normalizeId("rooms", to);
      if (!fromId || !toId) continue;
      for (;;) {
        if (b.spent()) return { done: false };
        const kept = await ctx.db.get(toId);
        if (!kept) throw new Error(`MERGE_KEPT_ROOM_GONE ${to}`);
        const rows = await ctx.db
          .query("messages")
          .withIndex("by_room_time", (q) => q.eq("roomId", fromId))
          .take(tuning.pageRows);
        b.read(rows.length + 1);
        if (rows.length === 0) break;
        let lastSeq = kept.lastSeq;
        for (const m of rows) {
          if (b.spent()) break;
          const seq = lastSeq === undefined ? undefined : ++lastSeq;
          await ctx.db.patch(m._id, { roomId: toId, ...(seq !== undefined ? { seq } : {}) });
          b.write();
          b.fix("messages.roomId");
        }
        if (lastSeq !== kept.lastSeq) await ctx.db.patch(toId, { lastSeq });
      }
    }
    return { done: true };
  },
};

// ── Walks ───────────────────────────────────────────────────────────────────

/** Tables the `rooms` walk visits, and the index that ranges them by room. */
export const ROOM_WALK_INDEX: Record<string, string> = {
  messages: "by_room_time",
  matches: "by_room_status",
  messageInteractions: "by_room_time",
  scheduledMessages: "by_room",
  vanishState: "by_room",
  groupCalls: "by_room_status",
  roomUserState: "by_room_user",
};
const ROOM_WALK_TABLES = Object.keys(ROOM_WALK_INDEX);

/** Patch `row` if it names `from` in `paths`; counts a fix. */
async function rewriteRow(
  ctx: MutationCtx,
  row: any,
  paths: string[],
  from: string,
  to: string,
  b: Budget,
  key: string,
): Promise<void> {
  if (paths.length === 0) return;
  const patch = rewritePatch(row, paths, from, to);
  if (!patch) return;
  await ctx.db.patch(row._id, patch);
  b.write();
  b.fix(key);
}

const roomsWalk: Step = {
  id: "walk:rooms",
  tier: 30,
  /**
   * Every room in the scope, every walked table in it, page by page (rows stay
   * in range: cursor `{r, t, c}`). The room row itself is checked when its
   * walk starts; a match's moves are rewritten with the match.
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const from = job.targetId;
    const to = a.into;
    const rooms = a.rooms ?? [];
    const c: { r: number; t: number; c: string | null } = job.cursor
      ? JSON.parse(job.cursor)
      : { r: 0, t: 0, c: null };
    const roomPaths = walkPaths("rooms", "rooms");
    const movePaths = walkPaths("matchMoves", "rooms");
    for (; c.r < rooms.length; c.r++, c.t = 0, c.c = null) {
      const roomId = ctx.db.normalizeId("rooms", rooms[c.r]);
      if (!roomId) continue;
      if (c.t === 0 && c.c === null) {
        const room = await ctx.db.get(roomId);
        b.read();
        if (room) await rewriteRow(ctx, room, roomPaths, from, to, b, "rooms.*");
      }
      for (; c.t < ROOM_WALK_TABLES.length; c.t++, c.c = null) {
        const table = ROOM_WALK_TABLES[c.t] as any;
        const paths = walkPaths(table, "rooms");
        for (;;) {
          if (b.spent()) return { done: false, cursor: JSON.stringify(c) };
          const rows = await pageIndex(ctx, table, ROOM_WALK_INDEX[table], roomId, c.c, tuning.pageRows);
          b.read(Math.max(rows.length, 1));
          if (rows.length === 0) break;
          for (const row of rows) {
            await rewriteRow(ctx, row, paths, from, to, b, `${table}.*`);
            if (table === "matches") {
              const moves = await ctx.db
                .query("matchMoves")
                .withIndex("by_match_seq", (q) => q.eq("matchId", row._id))
                .take(2000);
              b.read(moves.length + 1);
              for (const mv of moves) await rewriteRow(ctx, mv, movePaths, from, to, b, "matchMoves.userId");
            }
            c.c = indexCursor(table, ROOM_WALK_INDEX[table], row);
          }
        }
      }
    }
    return { done: true };
  },
};

/** Both accounts' ids, as the walks below range over both (pass 2 sees moved rows). */
function bothUsers(ctx: MutationCtx, job: Job, a: MergeArgs) {
  return [job.targetId, a.into]
    .map((id) => ctx.db.normalizeId("users", id))
    .filter((id): id is Id<"users"> => id !== null);
}

const callPeersWalk: Step = {
  id: "walk:callPeers",
  tier: 30,
  /**
   * The other side of each call: a 1:1 peer's row says `peerId: source`, found
   * through `by_call_user`; a group call's rows through `by_group_call_user`.
   * Then each fold's callers: their rows' `roomId`. Re-reads from the start
   * after a budget stop (bounded by both accounts' call history).
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const from = job.targetId;
    const to = a.into;
    const users = bothUsers(ctx, job, a);
    const c: { u: number; c: string | null } = job.cursor ? JSON.parse(job.cursor) : { u: 0, c: null };
    for (; c.u < users.length; c.u++, c.c = null) {
      const userId = users[c.u];
      for (;;) {
        if (b.spent()) return { done: false, cursor: JSON.stringify(c) };
        const rows = await pageIndex(ctx, "callLog", "by_user_started", userId, c.c, tuning.pageRows);
        b.read(Math.max(rows.length, 1));
        if (rows.length === 0) break;
        for (const row of rows) {
          const peers: any[] = row.callId
            ? await ctx.db
                .query("callLog")
                .withIndex("by_call_user", (q) => q.eq("callId", row.callId))
                .take(20)
            : row.groupCallId
              ? await ctx.db
                  .query("callLog")
                  .withIndex("by_group_call_user", (q) => q.eq("groupCallId", row.groupCallId))
                  .take(200)
              : [];
          b.read(peers.length + 1);
          for (const p of [row, ...peers]) {
            if (p.peerId === from) {
              await ctx.db.patch(p._id, { peerId: to as Id<"users"> });
              b.write();
              b.fix("callLog.peerId");
            }
          }
          c.c = indexCursor("callLog", "by_user_started", row);
        }
      }
    }
    // Folds: the callers' rows that name the absorbed room.
    for (const fold of a.folds ?? []) {
      const kept = ctx.db.normalizeId("rooms", fold.to);
      if (!kept) continue;
      const members = await ctx.db
        .query("roomMembers")
        .withIndex("by_room_user", (q) => q.eq("roomId", kept))
        .take(20);
      b.read(members.length + 1);
      for (const m of members) {
        const rows = await ctx.db
          .query("callLog")
          .withIndex("by_user_started", (q) => q.eq("userId", m.userId))
          .filter((q) => q.eq(q.field("roomId"), fold.from))
          .take(500);
        b.read(rows.length + 1);
        for (const row of rows) {
          await ctx.db.patch(row._id, { roomId: kept });
          b.write();
          b.fix("callLog.roomId");
        }
      }
    }
    return { done: true };
  },
};

const familyWalk: Step = {
  id: "walk:family",
  tier: 30,
  /**
   * Allowances, auto-yes budgets, gifts and decided requests name the guardian
   * on the CHILD's rows (and the child on the guardian's ledger). Family is
   * small (guardianships are capped), so each member's rows are read whole.
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const from = job.targetId;
    const to = a.into;
    const family = new Set<string>();
    for (const userId of bothUsers(ctx, job, a)) {
      family.add(userId);
      const asGuardian = await ctx.db
        .query("guardianships")
        .withIndex("by_guardian", (q) => q.eq("guardianId", userId))
        .take(50);
      const asChild = await ctx.db
        .query("guardianships")
        .withIndex("by_child", (q) => q.eq("childId", userId))
        .take(50);
      b.read(asGuardian.length + asChild.length + 2);
      for (const g of asGuardian) family.add(g.childId);
      for (const g of asChild) family.add(g.guardianId);
    }
    const walletPaths = walkPaths("lifelines", "family");
    const ledgerPaths = walkPaths("bananaLedger", "family");
    const requestPaths = walkPaths("bananaRequests", "family");
    for (const id of family) {
      const userId = id as Id<"users">;
      if (b.spent()) return { done: false };
      const wallet = await ctx.db
        .query("lifelines")
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .first();
      b.read();
      if (wallet) await rewriteRow(ctx, wallet, walletPaths, from, to, b, "lifelines.*From");
      const requests = await ctx.db
        .query("bananaRequests")
        .withIndex("by_child_status", (q) => q.eq("childId", userId))
        .take(500);
      b.read(requests.length + 1);
      for (const r of requests) await rewriteRow(ctx, r, requestPaths, from, to, b, "bananaRequests.decidedBy");
      const ledger = await ctx.db
        .query("bananaLedger")
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .take(5000);
      b.read(ledger.length + 1);
      for (const r of ledger) await rewriteRow(ctx, r, ledgerPaths, from, to, b, "bananaLedger.otherUserId");
    }
    return { done: true };
  },
};

const momentThreadsWalk: Step = {
  id: "walk:momentThreads",
  tier: 30,
  /** Replies naming the source sit under its moments or threads it commented in. */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const from = job.targetId;
    const to = a.into;
    const moments = new Set<string>();
    for (const userId of bothUsers(ctx, job, a)) {
      const own = await ctx.db
        .query("moments")
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .take(1000);
      const commented = await ctx.db
        .query("momentComments")
        .withIndex("by_user", (q) => q.eq("userId", userId))
        .take(2000);
      b.read(own.length + commented.length + 2);
      for (const m of own) moments.add(m._id);
      for (const c of commented) moments.add(c.momentId);
    }
    const paths = walkPaths("momentComments", "momentThreads");
    for (const id of moments) {
      if (b.spent()) return { done: false };
      const comments = await ctx.db
        .query("momentComments")
        .withIndex("by_moment_created", (q) => q.eq("momentId", id as Id<"moments">))
        .take(1000);
      b.read(comments.length + 1);
      for (const c of comments) await rewriteRow(ctx, c, paths, from, to, b, "momentComments.replyToUserId");
    }
    return { done: true };
  },
};

const foldersStep: Step = {
  id: "folders",
  tier: 48,
  /**
   * The source's folders join the survivor's, after them, up to the cap (the
   * rest go). Then every folder of a fold's members swaps the absorbed room
   * for the kept one in `include` / `exclude`.
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const [fromId, toId] = [job.targetId, a.into].map((id) => ctx.db.normalizeId("users", id));
    if (fromId && toId) {
      const theirs = await ctx.db
        .query("chatFolders")
        .withIndex("by_user_order", (q) => q.eq("userId", fromId))
        .take(MAX_FOLDERS + 1);
      if (theirs.length > 0) {
        const mine = await ctx.db
          .query("chatFolders")
          .withIndex("by_user_order", (q) => q.eq("userId", toId))
          .take(MAX_FOLDERS + 1);
        b.read(theirs.length + mine.length + 2);
        let order = mine.reduce((m, f) => Math.max(m, f.order), -1);
        let count = mine.length;
        for (const f of theirs) {
          if (count < MAX_FOLDERS) {
            await ctx.db.patch(f._id, { userId: toId, order: ++order });
            count++;
          } else {
            await ctx.db.delete(f._id);
          }
          b.write();
          b.fix("chatFolders.userId");
        }
      }
    }
    for (const fold of a.folds ?? []) {
      const kept = ctx.db.normalizeId("rooms", fold.to);
      if (!kept) continue;
      const members = await ctx.db
        .query("roomMembers")
        .withIndex("by_room_user", (q) => q.eq("roomId", kept))
        .take(20);
      b.read(members.length + 1);
      const owners = new Set<string>(members.map((m) => m.userId));
      if (toId) owners.add(toId);
      for (const owner of owners) {
        const folders = await ctx.db
          .query("chatFolders")
          .withIndex("by_user_order", (q) => q.eq("userId", owner as Id<"users">))
          .take(MAX_FOLDERS + 1);
        b.read(folders.length + 1);
        for (const f of folders) {
          const patch = rewritePatch(f, ["include[]", "exclude[]"], fold.from, fold.to);
          if (patch) {
            await ctx.db.patch(f._id, patch);
            b.write();
            b.fix("chatFolders.include/exclude");
          }
        }
      }
    }
    return { done: true };
  },
};

// ── Custom string-id and identity steps ─────────────────────────────────────

/**
 * Moves `fromId`'s sign-ins to `toId`, one per provider: when `toId` already
 * has that provider, `fromId`'s goes (its Apple grant revoked, since that
 * Apple ID will never sign in to this account again). Bounded (a few rows), so
 * `startUserMerge` runs it in the first transaction and a sign-in with the
 * source's Apple/Google lands in the survivor from that moment; the step
 * re-runs it as the verify pass's backstop.
 */
async function moveIdentities(
  ctx: MutationCtx,
  fromId: Id<"users">,
  toId: Id<"users">,
  read: (n: number) => void = () => {},
  moved: () => void = () => {},
) {
  const theirs = await ctx.db
    .query("socialIdentities")
    .withIndex("by_user", (q) => q.eq("userId", fromId))
    .take(20);
  const mine = await ctx.db
    .query("socialIdentities")
    .withIndex("by_user", (q) => q.eq("userId", toId))
    .take(20);
  read(theirs.length + mine.length + 2);
  for (const identity of theirs) {
    moved();
    if (mine.some((m) => m.provider === identity.provider)) {
      if (identity.appleRefreshToken) {
        await ctx.scheduler.runAfter(0, internal.socialAuth.revokeAppleGrant, {
          refreshToken: identity.appleRefreshToken,
        });
      }
      await ctx.db.delete(identity._id);
    } else {
      await ctx.db.patch(identity._id, { userId: toId });
    }
  }
}

const identitiesStep: Step = {
  id: "identities",
  tier: 48,
  /**
   * Sign-ins move to the survivor. One per provider: when the survivor already
   * has that provider, the source's goes (its Apple grant revoked, since that
   * Apple ID will never sign in to this account again).
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const fromId = ctx.db.normalizeId("users", job.targetId);
    const toId = ctx.db.normalizeId("users", a.into);
    if (!fromId || !toId) return { done: true };
    await moveIdentities(ctx, fromId, toId, (n) => b.read(n), () => {
      b.fix("socialIdentities.userId");
      b.write();
    });
    return { done: true };
  },
};

const fileRefsStep: Step = {
  id: "fileRefs",
  tier: 48,
  /**
   * `fileRefs.holderId` is an id in a string. The source's avatar moves to the
   * survivor when it has none (and is released otherwise); any other ref filed
   * under the source, or under an absorbed room, is released.
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const fromId = ctx.db.normalizeId("users", job.targetId);
    const toId = ctx.db.normalizeId("users", a.into);
    if (fromId && toId) {
      const source = await ctx.db.get(fromId);
      const survivor = await ctx.db.get(toId);
      b.read(2);
      const avatar = source?.avatarStorageId;
      if (source && survivor && avatar) {
        const fromHolder = { table: "users", id: fromId as string, field: "avatarStorageId" };
        const toHolder = { table: "users", id: toId as string, field: "avatarStorageId" };
        // Cleared first, so the release below does not see the source still using it.
        await ctx.db.patch(fromId, { avatarStorageId: undefined });
        if (!survivor.avatarStorageId) {
          await ctx.db.patch(toId, { avatarStorageId: avatar });
          try {
            await transferFile(ctx, avatar, fromHolder, toHolder);
          } catch {
            // An unclaimed legacy avatar has no ledger to move; the field is enough.
            await releaseFile(ctx, avatar, fromHolder).catch(() => undefined);
          }
        } else {
          await releaseFile(ctx, avatar, fromHolder);
        }
        b.write(3);
        b.fix("users.avatarStorageId");
      }
    }
    const holders = [job.targetId, ...(a.folds ?? []).map((f) => f.from)];
    for (const holderId of holders) {
      const refs = await ctx.db
        .query("fileRefs")
        .withIndex("by_holder", (q) => q.eq("holderId", holderId))
        .take(100);
      b.read(refs.length + 1);
      for (const ref of refs) {
        if (b.spent()) return { done: false };
        await releaseFile(ctx, ref.storageId, {
          table: ref.holderTable,
          id: ref.holderId,
          field: ref.field,
        });
        // A release of an untracked file can leave the row; it must go either way.
        if (await ctx.db.get(ref._id)) await ctx.db.delete(ref._id);
        b.write(2);
        b.fix("fileRefs.holderId");
      }
    }
    return { done: true };
  },
};

const reportsStep: Step = {
  id: "reports",
  tier: 48,
  /**
   * Reports name their target in a string (`by_target`), and a report filed in
   * an absorbed room names it in `roomId` (no index: found through the reported
   * people, the fold's members).
   */
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    const moves: { type: string; from: string; to: string }[] = [
      { type: "user", from: job.targetId, to: a.into },
      ...(a.folds ?? []).map((f) => ({ type: "room", from: f.from, to: f.to })),
    ];
    for (const m of moves) {
      const rows = await ctx.db
        .query("reports")
        .withIndex("by_target", (q) => q.eq("targetType", m.type).eq("targetId", m.from))
        .take(200);
      b.read(rows.length + 1);
      for (const r of rows) {
        await ctx.db.patch(r._id, { targetId: m.to });
        b.write();
        b.fix("reports.targetId");
      }
    }
    for (const fold of a.folds ?? []) {
      const kept = ctx.db.normalizeId("rooms", fold.to);
      if (!kept) continue;
      const members = await ctx.db
        .query("roomMembers")
        .withIndex("by_room_user", (q) => q.eq("roomId", kept))
        .take(20);
      b.read(members.length + 1);
      for (const member of members) {
        const rows = await ctx.db
          .query("reports")
          .withIndex("by_reportedUser", (q) => q.eq("reportedUserId", member.userId))
          .filter((q) => q.eq(q.field("roomId"), fold.from))
          .take(200);
        b.read(rows.length + 1);
        for (const r of rows) {
          await ctx.db.patch(r._id, { roomId: kept });
          b.write();
          b.fix("reports.roomId");
        }
      }
    }
    return { done: true };
  },
};

/**
 * Throttle scopes keyed `<scope>:<userId>` (or `<scope>:<userId>:<more>`) in
 * `rateBuckets` (`rateLimit.consume` call sites). Keys where the user is NOT
 * first (`ring:<caller>:<callee>`, `freqpair:<a>:<b>` seen from b,
 * `invitepair:<room>:<invitee>`) are left to `gcRateBuckets`, which drops any
 * window idle for a day: a counter, never data.
 */
export const USER_KEY_SCOPES = [
  "callq", "callfav", "ring", "ringh", "ice", "chatfolder", "upload", "freq", "freqpair",
  "gcallh", "gcallr", "edit", "read", "presence", "report", "react", "reactmsg", "invite",
  "roomcreate", "mergeoffer",
];

/**
 * Deletes `userId`'s throttle windows and failed-login counters, up to a
 * page per scope; calls `fix` per row. Returns false when the budget ran out.
 */
export async function dropUserCounters(
  ctx: MutationCtx,
  userId: string,
  b: Budget,
  fix: (key: string) => void,
): Promise<boolean> {
  for (const key of [`login:${userId}`, `recovery:${userId}`]) {
    const rows = await ctx.db
      .query("authAttempts")
      .withIndex("by_key", (q) => q.eq("key", key))
      .take(10);
    b.read(rows.length + 1);
    for (const r of rows) {
      await ctx.db.delete(r._id);
      b.write();
      fix("authAttempts.key");
    }
  }
  for (const scope of USER_KEY_SCOPES) {
    if (b.spent()) return false;
    const prefix = `${scope}:${userId}`;
    const rows = await ctx.db
      .query("rateBuckets")
      .withIndex("by_key", (q) => q.gte("key", prefix).lt("key", `${prefix}\uffff`))
      .take(200);
    b.read(rows.length + 1);
    for (const r of rows) {
      await ctx.db.delete(r._id);
      b.write();
      fix("rateBuckets.key");
    }
  }
  return true;
}

const countersStep: Step = {
  id: "counters",
  tier: 48,
  /** The source's throttle windows and failed-login counters go. */
  async run(ctx, job, b) {
    const done = await dropUserCounters(ctx, job.targetId, b, (k) => b.fix(k));
    return { done };
  },
};

/**
 * E2EE of the loser (docs/design/e2ee.html 8.8): its leaves are flagged
 * `removalPending` and unlinked, its devices (already tombstoned by the first
 * transaction's session revokes) are deleted with their key packages and
 * welcomes, so no `userId` or `deviceKeyId` names the deleted account.
 * Counts a fix per row, so the pass that finds nothing proves it is done.
 */
const e2eeStep: Step = {
  id: "e2ee",
  tier: 48,
  async run(ctx, job, b) {
    const fromId = ctx.db.normalizeId("users", job.targetId);
    if (!fromId) return { done: true };
    const done = await retireUserE2ee(
      ctx.db,
      fromId,
      {
        spent: () => b.spent(),
        read: (n) => b.read(n),
        write: (n) => {
          b.write(n);
          b.fix("e2ee");
        },
      },
      tuning.pageRows,
    );
    return { done };
  },
};

/**
 * A DM fold: the absorbed room's groups move to the kept room as `retired`.
 * Their messages keep `mlsGroupId` and still decrypt; the kept room's own
 * active group is untouched. Walks every status (a retired group moves too).
 */
const mlsFoldStep: Step = {
  id: "mlsFold",
  tier: 45,
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    for (const fold of a.folds ?? []) {
      const from = ctx.db.normalizeId("rooms", fold.from);
      const to = ctx.db.normalizeId("rooms", fold.to);
      if (!from || !to) continue;
      for (;;) {
        if (b.spent()) return { done: false };
        const groups = await ctx.db
          .query("mlsGroups")
          .withIndex("by_room_status", (q) => q.eq("roomId", from))
          .take(tuning.pageRows);
        b.read(Math.max(groups.length, 1));
        if (groups.length === 0) break;
        for (const g of groups) {
          await ctx.db.patch(g._id, { roomId: to, status: "retired" });
          b.write();
          b.fix("mlsGroups.roomId");
        }
        if (groups.length < tuning.pageRows) break;
      }
    }
    return { done: true };
  },
};

// ── Finish ──────────────────────────────────────────────────────────────────

/** Fold bookkeeping once nothing points at the absorbed room any more. */
async function finishFold(ctx: MutationCtx, fold: { from: string; to: string }) {
  const absorbedId = ctx.db.normalizeId("rooms", fold.from);
  const keptId = ctx.db.normalizeId("rooms", fold.to);
  if (!absorbedId || !keptId) return;
  const absorbed = await ctx.db.get(absorbedId);
  const kept = await ctx.db.get(keptId);
  if (!kept) return;
  if (absorbed && (absorbed.lastMessageTime ?? 0) > (kept.lastMessageTime ?? 0)) {
    await ctx.db.patch(keptId, {
      lastMessage: absorbed.lastMessage,
      lastMessageTime: absorbed.lastMessageTime,
      lastMessageSenderId: absorbed.lastMessageSenderId,
    });
  }
  // Moved messages are history, not unread: everyone has read up to the end.
  if (kept.lastSeq !== undefined) {
    const states = await ctx.db
      .query("roomUserState")
      .withIndex("by_room_user", (q) => q.eq("roomId", keptId))
      .take(50);
    for (const s of states) {
      await ctx.db.patch(s._id, { readSeq: kept.lastSeq, ownRuns: undefined, ownOverflow: undefined });
    }
  }
  if (absorbed) await ctx.db.delete(absorbedId);
}

const finishStep: Step = {
  id: "finish",
  tier: 1000,
  async run(ctx, job, b) {
    const a = await argsOf(ctx, job);
    // Fixes made earlier in THIS slice are still in the budget, not on the job.
    const fixes = (a.passFixes ?? 0) + b.fixes;
    const keys = [...new Set([...(a.passKeys ?? []), ...b.fixedKeys])];
    b.fixes = 0;
    b.fixedKeys = [];
    if (fixes > 0) {
      if (a.pass >= MAX_MERGE_PASSES) {
        const lastError = `MERGE_DIRTY pass=${a.pass} fixes=${fixes} keys=${keys.join(",")}`.slice(0, 200);
        console.error(`account merge FAILED source=${job.targetId} into=${a.into}: ${lastError}`);
        await ctx.db.patch(job._id, { state: "failed", lastError, finishedAt: Date.now() });
        await ctx.scheduler.runAfter(0, internal.deletions.alertFailed, { jobId: job._id });
        return { done: false };
      }
      await ctx.db.patch(job._id, {
        args: { ...a, pass: a.pass + 1, passFixes: 0, passKeys: [] },
      });
      b.write();
      return { done: false, restart: true };
    }

    // A clean pass: nothing names the source or an absorbed room.
    for (const fold of a.folds ?? []) await finishFold(ctx, fold);
    const toId = ctx.db.normalizeId("users", a.into);
    const fromId = ctx.db.normalizeId("users", job.targetId);
    if (toId) await syncProfile(ctx, toId);
    if (fromId && (await ctx.db.get(fromId))) await ctx.db.delete(fromId);
    b.write(4);
    console.log(`account merge done source=${job.targetId} into=${a.into} passes=${a.pass}`);
    return { done: true };
  },
};

// ── The plan ────────────────────────────────────────────────────────────────

const STEP_RULES = new Set(["repoint", "unique", "drop"]);

function buildMergeSteps(): Step[] {
  const steps: Step[] = [
    collectStep,
    foldMessagesStep,
    roomsWalk,
    callPeersWalk,
    familyWalk,
    momentThreadsWalk,
    foldersStep,
    identitiesStep,
    fileRefsStep,
    reportsStep,
    countersStep,
    e2eeStep,
    mlsFoldStep,
    finishStep,
  ];
  for (const [key, rule] of Object.entries(MERGE_RULES)) {
    if (!STEP_RULES.has(rule.rule)) continue;
    const ref = REFS.get(key);
    if (!ref) continue; // the coverage test reports it
    steps.push(ruleStep(key, rule, ref.target === "users" ? "user" : "room"));
  }
  return steps;
}

export const mergeSteps: Step[] = buildMergeSteps();

/** Custom step ids `MERGE_RULES` may name (`custom.step`), checked by the test. */
export const CUSTOM_MERGE_STEPS = new Set(["folders", "identities", "fileRefs", "reports", "foldMessages", "counters", "e2ee", "mlsFold"]);
/** Walk names that have a step, checked by the test. */
export const WALK_STEPS = new Set<WalkName>(["rooms", "callPeers", "family", "momentThreads", "folders"]);

// ── Start ───────────────────────────────────────────────────────────────────

/** Why a pair of accounts cannot be merged, or null when they can. */
export function mergeRefusal(source: any, survivor: any): string | null {
  if (!source || !survivor) return "USER_NOT_FOUND";
  if (source._id === survivor._id) return ERR_MERGE_SAME;
  for (const u of [source, survivor]) {
    if (isTombstoned(u)) return "ACCOUNT_GONE";
    if (u.accountType === "child") return "CHILD_ACCOUNT";
    if (u.suspendedAt !== undefined) return "SUSPENDED";
    if (isSystemAccount(u) || isModerationStaff(u)) return "STAFF_ACCOUNT";
  }
  return null;
}

/** The survivor's fields to fill from the source (blanks only; see the doc). */
export function filledFields(source: any, survivor: any): Record<string, any> {
  const out: Record<string, any> = {};
  const blank = (k: string) => survivor[k] === undefined && source[k] !== undefined;
  for (const k of ["email", "birthYear", "birthMonth", "ageGivenAt", "termsAcceptedAt", "termsVersion", "lastNudgedDayKey"]) {
    if (blank(k)) out[k] = source[k];
  }
  // A name that is just the handle is the sign-up default, not a choice.
  if (source.name && (!survivor.name || survivor.name === survivor.username)) out.name = source.name;
  if (source.visibility) out.visibility = { ...source.visibility, ...(survivor.visibility ?? {}) };
  if (source.createdAt < survivor.createdAt) out.createdAt = source.createdAt;
  if (out.name !== undefined) out.searchName = searchNameOf(survivor.username, out.name);
  return out;
}

/**
 * The bounded first transaction: refuse what cannot merge, fill the survivor's
 * blanks, close every gate on the source (tombstone, free the handle, revoke
 * sessions, hide the profile) and queue the job. Returns the job id. A running
 * merge of the same source is returned as it is.
 */
export async function startUserMerge(
  ctx: MutationCtx,
  sourceId: Id<"users">,
  survivorId: Id<"users">,
  reason: string,
): Promise<Id<"deletions">> {
  const running = await ctx.db
    .query("deletions")
    .withIndex("by_target", (q) => q.eq("kind", "mergeUser").eq("targetId", sourceId))
    .order("desc")
    .take(5);
  const live = running.find((j) => j.state === "running");
  if (live) return live._id;

  const source = await ctx.db.get(sourceId);
  const survivor = await getLiveUser(ctx, survivorId);
  const refusal = mergeRefusal(source, survivor);
  if (refusal) throw new Error(`${ERR_MERGE_REFUSED}:${refusal}`);

  const fill = filledFields(source, survivor);
  if (Object.keys(fill).length > 0) await ctx.db.patch(survivorId, fill);

  await ctx.db.patch(sourceId, {
    deletingAt: Date.now(),
    username: `merged:${sourceId}`,
    searchName: "",
    voipToken: undefined,
    fcmToken: undefined,
  });
  await tombstoneProfile(ctx, sourceId);
  const now = Date.now();
  const sessions = await ctx.db
    .query("sessions")
    .withIndex("by_user_live_seen", (q) => q.eq("userId", sourceId).eq("revokedAt", undefined))
    .take(FIRST_TX_SESSIONS);
  for (const s of sessions) await ctx.db.patch(s._id, { revokedAt: now, revokedReason: "deleted" });
  await clearPresence(ctx, sourceId);
  await moveIdentities(ctx, sourceId, survivorId);

  return await enqueueDeletion(ctx, {
    kind: "mergeUser",
    targetId: sourceId,
    args: { into: survivorId, pass: 1, passFixes: 0, passKeys: [] },
    reason,
  });
}

// Exported for the coverage test.
export { REFS as MERGE_REFS };
