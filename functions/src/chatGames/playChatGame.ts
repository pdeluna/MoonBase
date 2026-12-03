import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { parsePlayChatGameInput } from "./input";
import { rollGame, secureRng, type Rng } from "./roll";
import { fallbackText } from "./summary";

export type ChatGameErrorCode =
  | "unauthenticated"
  | "invalid-argument"
  | "permission-denied"
  | "already-exists";

// Thrown by the plain function. The onCall wrapper maps it to HttpsError.
export class ChatGameError extends Error {
  readonly code: ChatGameErrorCode;

  constructor(code: ChatGameErrorCode, message: string) {
    super(message);
    this.name = "ChatGameError";
    this.code = code;
  }
}

export interface PlayChatGameDeps {
  db: Firestore;
  uid: string | null;
  input: unknown;
  rng?: Rng;
}

export interface PlayChatGameResult {
  messageId: string;
}

// gRPC ALREADY_EXISTS, raised by DocumentReference.create() on an existing doc.
const ALREADY_EXISTS = 6;

export async function playChatGame(deps: PlayChatGameDeps): Promise<PlayChatGameResult> {
  if (deps.uid === null) {
    throw new ChatGameError("unauthenticated", "sign-in-required");
  }
  const parsed = parsePlayChatGameInput(deps.input);
  if (parsed === null) {
    throw new ChatGameError("invalid-argument", "invalid-game-request");
  }
  const { baseId, requestId, request } = parsed;

  const base = await deps.db.doc(`bases/${baseId}`).get();
  const members: unknown = base.get("memberUids");
  if (!base.exists || !Array.isArray(members) || !members.includes(deps.uid)) {
    throw new ChatGameError("permission-denied", "not-a-member");
  }

  const ref = deps.db.doc(`bases/${baseId}/messages/${requestId}`);
  // Check before rolling so a retry never burns a new roll (and so the
  // retry test's throwing rng fails loudly if this order regresses).
  const existingBefore = await ref.get();
  if (existingBefore.exists) {
    if (
      existingBefore.get("authorUid") !== deps.uid ||
      existingBefore.get("game") === undefined
    ) {
      throw new ChatGameError("already-exists", "request-id-in-use");
    }
    logger.info("playChatGame: retry returned the existing result", {
      baseId,
      requestId,
    });
    return { messageId: requestId };
  }

  const game = rollGame(request, deps.rng ?? secureRng);
  try {
    await ref.create({
      authorUid: deps.uid,
      text: fallbackText(game),
      createdAt: FieldValue.serverTimestamp(),
      schemaVersion: 1,
      mediaPaths: [],
      game,
    });
  } catch (err) {
    if ((err as { code?: unknown }).code !== ALREADY_EXISTS) throw err;
    // Concurrent first attempts: another create won the race. Return the
    // first result's id; never write a second. The id must belong to this
    // caller's game.
    const existing = await ref.get();
    if (existing.get("authorUid") !== deps.uid || existing.get("game") === undefined) {
      throw new ChatGameError("already-exists", "request-id-in-use");
    }
    logger.info("playChatGame: retry returned the existing result", {
      baseId,
      requestId,
    });
  }
  return { messageId: requestId };
}
