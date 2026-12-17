/**
 * The words of a whisper push (docs/design/whispers.html 4.5), per language.
 *
 * Every word around the sender's text is ours, so each recipient reads it in
 * their own language: the one on their most recently used handset
 * (`userDevices.locale`), as a reaction push is (see `notifications.ts`
 * `reactionCopyFor`). The same 12 languages the app ships. The list of people
 * is never in a push, only the sender's name and the text.
 */
type WhisperCopy = {
  /** `{name}` the sender, `{text}` what they said (or its kind, "📷 Image"). */
  line: string;
  /** No text on a lock screen: vanishing messages, or a reader hiding previews. */
  hidden: string;
};

export const WHISPER_COPY: Record<string, WhisperCopy> = {
  en: { line: "{name} whispered: {text}", hidden: "New whisper" },
  tr: { line: "{name} fısıldadı: {text}", hidden: "Yeni fısıltı" },
  es: { line: "{name} susurró: {text}", hidden: "Nuevo susurro" },
  fr: { line: "{name} a chuchoté : {text}", hidden: "Nouveau chuchotement" },
  pt: { line: "{name} sussurrou: {text}", hidden: "Novo sussurro" },
  "pt-br": { line: "{name} sussurrou: {text}", hidden: "Novo sussurro" },
  sv: { line: "{name} viskade: {text}", hidden: "Ny viskning" },
  ar: { line: "{name} همس: {text}", hidden: "همسة جديدة" },
  hi: { line: "{name} ने फुसफुसाया: {text}", hidden: "नई फुसफुसाहट" },
  ja: { line: "{name}がささやきました: {text}", hidden: "新しいささやき" },
  ko: { line: "{name}님이 속삭였어요: {text}", hidden: "새 귓속말" },
  zh: { line: "{name} 悄悄说: {text}", hidden: "新的悄悄话" },
};

export function whisperCopyFor(tag: string | undefined): WhisperCopy {
  if (!tag) return WHISPER_COPY.en;
  const norm = tag.toLowerCase().replace(/_/g, "-");
  return WHISPER_COPY[norm] ?? WHISPER_COPY[norm.split("-")[0]] ?? WHISPER_COPY.en;
}

/** The banner line for one whisper, in [tag]'s language. [text] null = hide it. */
export function whisperLine(tag: string | undefined, name: string, text: string | null): string {
  const copy = whisperCopyFor(tag);
  return text === null
    ? copy.hidden
    : copy.line.replace("{name}", name).replace("{text}", text);
}
