/**
 * Reading message rows in a world where some of them are ciphertext
 * (docs/design/e2ee.html 9.2, decision 2026-12-06: no forced minimum version).
 *
 * An E2EE row carries `ct` and an empty `content`. A build that cannot decrypt
 * (every build in the stores today, and a new build whose device has no keys
 * yet) must still get a row it can draw: the transcript queries pass every row
 * through [shapeForReader], which
 *
 *  - for a caller whose CURRENT session has a live, registered `e2eeDevices`
 *    row returns the row as stored (with `ct`);
 *  - for everybody else returns the same row with `type: "text"`, `content` =
 *    a localized "Update MonkeyHub to read this message", and no `ct`, `frank`
 *    or blob ids. An old build then renders an ordinary text bubble; it never
 *    sees a field it does not know the meaning of.
 *
 * Cost: nothing for a page with no E2EE row. Otherwise one session get (the
 * row the auth wrapper already read, so no new dependency) and one
 * `e2eeDevices.by_user_device` probe per query RUN, memoized on the [Reader]; a
 * caller that cannot decrypt pays one more `userDevices` probe for its locale.
 *
 * Pure of `_generated/server` builders, so any file may import it.
 */
import type { Id } from "./_generated/dataModel";
import { callerSessionId } from "./sessionCore";

/** `rooms.lastMessage` of an E2EE room: the server has no text to preview. */
export const E2EE_ROOM_PREVIEW = "🔒 Encrypted message";

/** What the report and staff tools say instead of content they cannot hold. */
export const E2EE_NO_CONTENT = "[end-to-end encrypted message]";

/**
 * "Update MonkeyHub to read this message", in the app's 12 languages. Same
 * locale set and fallback rule as `push.ts` (`secretPreviewFor`). No em dashes.
 */
const UPDATE_TO_READ: Record<string, string> = {
  en: "Update MonkeyHub to read this message",
  tr: "Bu mesajı okumak için MonkeyHub'ı güncelle",
  es: "Actualiza MonkeyHub para leer este mensaje",
  fr: "Mets à jour MonkeyHub pour lire ce message",
  pt: "Atualiza o MonkeyHub para ler esta mensagem",
  "pt-br": "Atualize o MonkeyHub para ler esta mensagem",
  sv: "Uppdatera MonkeyHub för att läsa det här meddelandet",
  ar: "حدّث MonkeyHub لقراءة هذه الرسالة",
  hi: "इस संदेश को पढ़ने के लिए MonkeyHub अपडेट करें",
  ja: "このメッセージを読むには MonkeyHub を更新してください",
  ko: "이 메시지를 읽으려면 MonkeyHub를 업데이트하세요",
  zh: "更新 MonkeyHub 以阅读此消息",
};

export function updateToReadFor(tag: string | undefined): string {
  const norm = (tag ?? "en").toLowerCase().replace("_", "-");
  return UPDATE_TO_READ[norm] ?? UPDATE_TO_READ[norm.split("-")[0]] ?? UPDATE_TO_READ.en;
}

/** True for a row whose payload is ciphertext. */
export function isE2eeRow(m: { e2ee?: unknown } | null | undefined): boolean {
  return m?.e2ee === 1;
}

/**
 * The text a server-side reader may use for [m]: `content`, or "" for an E2EE
 * row, which holds none. Use this wherever a reader would otherwise read
 * `m.content` and then filter, search, quote or copy it.
 */
export function plainContentOf(m: { e2ee?: unknown; content?: string }): string {
  return isE2eeRow(m) ? "" : (m.content ?? "");
}

/** Per query RUN: whether the caller's session can decrypt, and its locale. */
export interface Reader {
  canDecrypt(): Promise<boolean>;
  placeholder(): Promise<string>;
}

/**
 * The reader for the current call. `canDecrypt` is true when the session the
 * call came in on belongs to an install with a live `e2eeDevices` row (rule E2
 * keeps that in step with the session). A call outside the auth wrappers has no
 * session and so cannot decrypt, which is the safe answer.
 */
export function readerFor(ctx: any): Reader {
  let can: Promise<boolean> | undefined;
  let locale: Promise<string> | undefined;
  let who: { userId: Id<"users">; deviceId: string } | null | undefined;
  const session = async () => {
    if (who !== undefined) return who;
    const sessionId = callerSessionId(ctx);
    const row = sessionId ? await ctx.db.get(sessionId) : null;
    who = row && row.revokedAt === undefined ? { userId: row.userId, deviceId: row.deviceId } : null;
    return who;
  };
  return {
    canDecrypt() {
      can ??= (async () => {
        const s = await session();
        if (!s) return false;
        const devices = await ctx.db
          .query("e2eeDevices")
          .withIndex("by_user_device", (q: any) => q.eq("userId", s.userId).eq("deviceId", s.deviceId))
          .take(10);
        return devices.some((d: any) => d.revokedAt === undefined);
      })();
      return can;
    },
    placeholder() {
      locale ??= (async () => {
        const s = await session();
        if (!s) return updateToReadFor(undefined);
        const row = await ctx.db
          .query("userDevices")
          .withIndex("by_user_device", (q: any) => q.eq("userId", s.userId).eq("deviceId", s.deviceId))
          .first();
        return updateToReadFor(row?.locale);
      })();
      return locale;
    },
  };
}

/**
 * [m] as [reader] may see it. A plaintext row is returned untouched (no
 * allocation, no read). See the file header for the two E2EE shapes.
 */
export async function shapeForReader(m: any, reader: Reader): Promise<any> {
  if (!isE2eeRow(m)) return m;
  if (await reader.canDecrypt()) return m;
  const {
    ct: _ct,
    frank: _frank,
    mediaStorageId: _media,
    posterStorageId: _poster,
    stickerStorageId: _sticker,
    ...rest
  } = m;
  return { ...rest, type: "text", content: await reader.placeholder() };
}
