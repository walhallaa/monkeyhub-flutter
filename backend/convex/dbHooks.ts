import {
  internalMutation as baseInternalMutation,
  mutation as baseMutation,
} from "./_generated/server";
import { COUNTED_FIELDS, applyMessageChange } from "./contentCountsCore";
import { applyLeafChange, onSessionEnded } from "./e2eeCore";
import { IDENTITY_EMAIL_FIELDS, refreshContactKeys } from "./contactKeysCore";
import {
  FRIEND_PENDING_FIELDS,
  INVITE_PENDING_FIELDS,
  PUSH_DEVICE_FIELDS,
  PUSH_SESSION_FIELDS,
  applyPendingChange,
  refreshPushState,
} from "./userDerivedCore";
import {
  noteDeletedMessage,
  noteOwnMessage,
  prepareMessageInsert,
  prepareRoomInsert,
} from "./roomStateCore";

/**
 * Write hooks: derived data kept true by the database layer itself, rather
 * than by every call site remembering to update it.
 *
 * Every mutation in the backend is built from the two builders below (the
 * authenticated ones in `functions.ts` wrap [mutation]). Each hands its
 * handler a `ctx.db` that behaves exactly like Convex's, except that a write
 * to a hooked table also runs that table's hook in the same transaction. So a
 * derived row commits or rolls back with the write that moved it.
 *
 * `dbHooks.test.ts` fails if any file imports `mutation` or
 * `internalMutation` from `_generated/server` directly, which is the only way
 * to write without the hooks.
 *
 * ## Hooks
 *
 *  - `messages` → `roomContentCounts` (see `contentCounts.ts`). Inserts cost
 *    nothing extra to classify. A patch that touches none of
 *    [COUNTED_FIELDS] (reactions, receipts, edits to text without links,
 *    the bulk of message writes) returns before any read. A delete or replace
 *    reads the old row once.
 *  - `userDevices` and `sessions` → `userPushState` (see `userDerivedCore.ts`).
 *    Recomputed for the owner when a push-relevant field changes (tokens,
 *    pushEnabled, locale, revokedAt, deviceId). `lastSeenAt`-style touches skip.
 *  - `messages` → per-room sequence (C1, `roomStateCore.ts`). An insert gets
 *    `seq = rooms.lastSeq + 1` (rooms with no `lastSeq` yet are left to the
 *    backfill), the sender's `roomUserState` is advanced or given an own-run,
 *    and a delete leaves a `messageGaps` row (not for a room being torn down).
 *  - `rooms` → an insert is born with `lastSeq: 0`.
 *  - `friendships` and `roomInvitations` → `userBadgeCounts`. Moved by exact
 *    deltas when status/stage/recipient change.
 *  - `sessions` → `e2eeDevices` (rule E2, `e2eeCore.onSessionEnded`). A session
 *    going from live to revoked or deleted, with no other live session for the
 *    same (user, deviceId), revokes that device: tombstone, key packages and
 *    welcomes deleted, leaves flagged `removalPending`. Deferred to the end of
 *    the mutation, so re-minting a session on the same device keeps the device.
 *  - `mlsLeaves` → `mlsGroups.pendingRemovals` (`e2eeCore.applyLeafChange`).
 *  - `socialIdentities` → `contactKeys` (`contactKeysCore.ts`), only for an
 *    account that turned contact sync on, and only when an email changes.
 */

type Hook = {
  /** Insert only: may return a changed value to write (the message's `seq`). Gets the raw db. */
  prepare?(db: any, value: any): Promise<any> | any;
  /** Fields whose change matters; a patch touching none returns before any read. null = every write. */
  fields: readonly string[] | null;
  /**
   * Called after the write with the row before (null on insert) and after
   * (null on delete). [defer] queues work to run once per key at the end of
   * the mutation (before it commits): a derived row that is a function of many
   * source rows is recomputed once, not once per source write.
   */
  apply(db: any, before: any, after: any, defer: Defer, env: HookEnv): Promise<void>;
};

/**
 * What a hook may need beyond the raw `db`: the hooked `db` (for writes whose
 * own hooks must run, like flagging leaves) and the scheduler (batches).
 */
type HookEnv = { db: any; scheduler: any; inline?: { left: number } };

/** Queues [run] under [key] (deferred mode) or runs it now (immediate mode). Always awaited. */
type Defer = (key: string, run: () => Promise<void>) => Promise<void>;

/** Runs every queued job once, in queue order; jobs may queue more. */
async function flush(queue: Map<string, () => Promise<void>>): Promise<void> {
  while (queue.size > 0) {
    const [key, run] = queue.entries().next().value as [string, () => Promise<void>];
    queue.delete(key);
    await run();
  }
}

async function applyMessage(db: any, before: any, after: any): Promise<void> {
  await applyMessageChange(db, before, after);
  if (before === null && after) await noteOwnMessage(db, after);
  else if (after === null && before) await noteDeletedMessage(db, before);
}

const HOOKS: Record<string, Hook> = {
  messages: { fields: COUNTED_FIELDS, prepare: prepareMessageInsert, apply: applyMessage },
  // No patch ever matches, so a room patch costs nothing extra; only an insert
  // (and, rarely, a delete) passes through.
  rooms: { fields: [], prepare: (_db, value) => prepareRoomInsert(value), apply: async () => {} },
  userDevices: {
    fields: PUSH_DEVICE_FIELDS,
    apply: async (db, before, after, defer) => {
      for (const id of new Set([before?.userId, after?.userId])) {
        if (id) await defer(`push:${id}`, () => refreshPushState(db, id));
      }
    },
  },
  sessions: {
    fields: PUSH_SESSION_FIELDS,
    // "Sign out everywhere" revokes up to 50 sessions in one mutation: one
    // recompute at the end, not 50.
    apply: async (db, before, after, defer, env) => {
      for (const id of new Set([before?.userId, after?.userId])) {
        if (id) await defer(`push:${id}`, () => refreshPushState(db, id));
      }
      // Rule E2: a live session ended (revoked or deleted).
      if (before && before.revokedAt === undefined && (after === null || after.revokedAt !== undefined)) {
        await defer(`e2ee:${before.userId}:${before.deviceId}`, () =>
          onSessionEnded(env, before.userId, before.deviceId),
        );
      }
    },
  },
  // Linking, unlinking or a changed email moves the keys people are found by.
  socialIdentities: {
    fields: IDENTITY_EMAIL_FIELDS,
    apply: async (db, before, after, defer) => {
      for (const id of new Set([before?.userId, after?.userId])) {
        if (id) await defer(`contactKeys:${id}`, () => refreshContactKeys(db, id));
      }
    },
  },
  // Only a change of `removalPending` matters; leaf inserts and deletes always pass.
  mlsLeaves: {
    fields: ["removalPending"],
    apply: (db, before, after) => applyLeafChange(db, before, after),
  },
  friendships: {
    fields: FRIEND_PENDING_FIELDS,
    apply: (db, before, after) => applyPendingChange(db, "friend", before, after),
  },
  roomInvitations: {
    fields: INVITE_PENDING_FIELDS,
    apply: (db, before, after) => applyPendingChange(db, "invite", before, after),
  },
};

function touches(hook: Hook, value: Record<string, unknown> | undefined): boolean {
  if (!value) return false;
  if (hook.fields === null) return true;
  for (const k of hook.fields) if (k in value) return true;
  return false;
}

/** Whether [value] moves any of [hook]'s fields away from [before]. */
function changesHookedField(hook: Hook, before: any, value: Record<string, unknown>): boolean {
  if (hook.fields === null) return true;
  for (const k of hook.fields) {
    if (!(k in value)) continue;
    const a = before[k];
    const b = value[k];
    if (a === b) continue;
    if (a !== null && b !== null && typeof a === "object" && typeof b === "object" &&
        JSON.stringify(a) === JSON.stringify(b)) continue;
    return true;
  }
  return false;
}

/**
 * The id and table a write was aimed at, from either call shape:
 * `patch(id, value)` or `patch("table", id, value)`. `hook` is the table's
 * hook, when it has one.
 */
function target(db: any, args: any[]): { id: any; rest: any[]; hook: Hook | undefined } {
  if (typeof args[0] === "string" && args.length >= 2 && typeof args[1] === "string") {
    // The two-string form is ambiguous only in shape: a table name is never an
    // id, and `normalizeId` settles which one this is.
    if (db.normalizeId(args[0], args[1]) !== null) {
      return { id: args[1], rest: args.slice(2), hook: HOOKS[args[0]] };
    }
  }
  const id = args[0];
  for (const table of Object.keys(HOOKS)) {
    if (db.normalizeId(table, id) !== null) {
      return { id, rest: args.slice(1), hook: HOOKS[table] };
    }
  }
  return { id, rest: args.slice(1), hook: undefined };
}

/**
 * [db] with the write hooks. With [defer] (the mutation builders pass one),
 * deferred work runs at the end of the mutation; without it (tests calling
 * this directly), it runs immediately.
 */
export function hookDb(db: any, defer?: Defer, scheduler?: any): any {
  const later: Defer = defer ?? ((_key, run) => run());
  // Filled once the proxy exists; hooks that must write through the hooks get it.
  const env: HookEnv = { db: undefined, scheduler };
  const overrides: Record<string, any> = {
    async insert(table: string, value: any) {
      const hook = HOOKS[table];
      const row = hook?.prepare ? await hook.prepare(db, value) : value;
      const id = await db.insert(table, row);
      if (hook) await hook.apply(db, null, row, later, env);
      return id;
    },
    async patch(...args: any[]) {
      const { id, rest, hook } = target(db, args);
      const value = rest[0];
      if (!hook || !touches(hook, value)) return db.patch(...args);
      const before = await db.get(id);
      await db.patch(...args);
      // A patch that names a hooked field but leaves its value as it was (a
      // device re-registering with the same platform) changes nothing derived.
      if (before && !changesHookedField(hook, before, value)) return;
      // An `undefined` in a patch unsets the field, and reads as unset to
      // `contribution` too, so the merge is exact.
      await hook.apply(db, before, before ? { ...before, ...value } : null, later, env);
    },
    async replace(...args: any[]) {
      const { id, rest, hook } = target(db, args);
      if (!hook) return db.replace(...args);
      const before = await db.get(id);
      await db.replace(...args);
      await hook.apply(db, before, { ...rest[0], roomId: rest[0]?.roomId ?? before?.roomId }, later, env);
    },
    async delete(...args: any[]) {
      const { id, hook } = target(db, args);
      if (!hook) return db.delete(...args);
      const before = await db.get(id);
      await db.delete(...args);
      if (before) await hook.apply(db, before, null, later, env);
    },
  };
  const proxy = new Proxy(db, {
    get(t, prop, _receiver) {
      if (typeof prop === "string" && prop in overrides) return overrides[prop];
      const value = Reflect.get(t, prop, t);
      return typeof value === "function" ? value.bind(t) : value;
    },
  });
  env.db = proxy;
  return proxy;
}

/**
 * The handler's context with the hooked `db`. A spread, not a prototype
 * wrapper: `deletionCore.ts` spreads the context it is given, and a spread of
 * a prototype wrapper keeps only its own keys, losing `scheduler` and
 * `storage`. That same spread, live in production, is the evidence that
 * Convex's context keys are own and enumerable.
 */
function hookCtx(ctx: any, queue: Map<string, () => Promise<void>>): any {
  const defer: Defer = async (key, run) => {
    if (!queue.has(key)) queue.set(key, run);
  };
  return { ...ctx, db: hookDb(ctx.db, defer, ctx.scheduler) };
}

/**
 * Runs [handler] with the hooked context, then the deferred hook work, all in
 * the same transaction: a throw anywhere rolls back everything, and derived
 * rows commit with the writes that moved them.
 */
async function runHooked(handler: any, ctx: any, args: any): Promise<any> {
  const queue = new Map<string, () => Promise<void>>();
  const result = await handler(hookCtx(ctx, queue), args);
  await flush(queue);
  return result;
}

function hooked(builder: any): any {
  return (def: any) => {
    if (typeof def === "function") {
      return builder((ctx: any, args: any) => runHooked(def, ctx, args));
    }
    return builder({
      ...def,
      handler: (ctx: any, args: any) => runHooked(def.handler, ctx, args),
    });
  };
}

/** `internalMutation`, with the write hooks. Import this, never the generated one. */
export const internalMutation: typeof baseInternalMutation = hooked(baseInternalMutation);

/** `mutation`, with the write hooks. `functions.ts` builds every public mutation on it. */
export const mutation: typeof baseMutation = hooked(baseMutation);
