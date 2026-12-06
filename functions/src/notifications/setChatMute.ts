import {
  FieldValue,
  Timestamp,
  type Firestore,
} from "firebase-admin/firestore";
import { CHAT_MUTE_FOREVER } from "./notifyChatMessage";

export type ChatMuteErrorCode =
  | "unauthenticated"
  | "invalid-argument"
  | "permission-denied";

// Thrown by the plain function. The onCall wrapper maps it to HttpsError.
export class ChatMuteError extends Error {
  readonly code: ChatMuteErrorCode;

  constructor(code: ChatMuteErrorCode, message: string) {
    super(message);
    this.name = "ChatMuteError";
    this.code = code;
  }
}

export type ChatMuteChoice = 1 | 2 | 4 | 8 | "forever" | "off";

export interface SetChatMuteDeps {
  db: Firestore;
  uid: string | null;
  input: unknown;
  /** Injected in unit tests. Production uses Timestamp.now(). */
  now?: Timestamp;
}

export interface SetChatMuteResult {
  chatMutedUntilMs: number | null;
}

const HOUR_CHOICES = new Set<number>([1, 2, 4, 8]);

export function parseSetChatMuteInput(
  input: unknown,
): { baseId: string; choice: ChatMuteChoice } | null {
  if (input == null || typeof input !== "object") return null;
  const record = input as Record<string, unknown>;
  const baseId = record.baseId;
  if (typeof baseId !== "string" || baseId.trim().length === 0) return null;
  const choice = parseChoice(record.choice);
  if (choice === null) return null;
  return { baseId: baseId.trim(), choice };
}

function parseChoice(value: unknown): ChatMuteChoice | null {
  if (value === "forever" || value === "off") return value;
  if (typeof value === "number" && HOUR_CHOICES.has(value)) {
    return value as 1 | 2 | 4 | 8;
  }
  // JSON may deliver hour choices as strings.
  if (typeof value === "string" && /^\d+$/.test(value)) {
    const n = Number(value);
    if (HOUR_CHOICES.has(n)) return n as 1 | 2 | 4 | 8;
  }
  return null;
}

export function chatMutedUntilForChoice(
  choice: ChatMuteChoice,
  now: Timestamp,
): Timestamp | null {
  if (choice === "off") return null;
  if (choice === "forever") {
    return Timestamp.fromDate(CHAT_MUTE_FOREVER);
  }
  return Timestamp.fromMillis(now.toMillis() + choice * 60 * 60 * 1000);
}

// Sets or clears bases/{baseId}/memberSettings/{uid}.chatMutedUntil using the
// server clock. Clients never write that field.
export async function setChatMute(
  deps: SetChatMuteDeps,
): Promise<SetChatMuteResult> {
  if (deps.uid === null) {
    throw new ChatMuteError("unauthenticated", "sign-in-required");
  }
  const parsed = parseSetChatMuteInput(deps.input);
  if (parsed === null) {
    throw new ChatMuteError("invalid-argument", "invalid-mute-request");
  }
  const { baseId, choice } = parsed;

  const base = await deps.db.doc(`bases/${baseId}`).get();
  const members: unknown = base.get("memberUids");
  if (!base.exists || !Array.isArray(members) || !members.includes(deps.uid)) {
    throw new ChatMuteError("permission-denied", "not-a-member");
  }

  const now = deps.now ?? Timestamp.now();
  const until = chatMutedUntilForChoice(choice, now);
  const ref = deps.db.doc(`bases/${baseId}/memberSettings/${deps.uid}`);
  await ref.set(
    {
      chatMutedUntil:
        until === null ? FieldValue.delete() : until,
      updatedBy: deps.uid,
      updatedAt: FieldValue.serverTimestamp(),
      schemaVersion: 1,
    },
    { merge: true },
  );

  return { chatMutedUntilMs: until === null ? null : until.toMillis() };
}
