import {
  FieldValue,
  Timestamp,
  type Firestore,
  type Query,
  type QueryDocumentSnapshot,
} from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { AccessToken, TrackSource } from "livekit-server-sdk";
import { isSegment } from "./ids";
import type { RoomGateway } from "./roomGateway";
import { buildRoomName } from "./roomName";

export const RECONCILE_GRACE_MS = 2 * 60 * 1000;
export const TOKEN_TTL_SECONDS = 15 * 60;

export type CallErrorCode =
  | "unauthenticated"
  | "invalid-argument"
  | "permission-denied"
  | "failed-precondition"
  | "resource-exhausted"
  | "internal";

// Thrown by the plain function. The onCall wrapper maps this to HttpsError.
export class CallError extends Error {
  readonly code: CallErrorCode;

  constructor(code: CallErrorCode, message: string) {
    super(message);
    this.name = "CallError";
    this.code = code;
  }
}

const LOCK_DOC_ID = "call";

export interface TokenConfig {
  apiKey: string;
  apiSecret: string;
  url: string;
  ttlSeconds: number;
}

export interface JoinCallDeps {
  db: Firestore;
  rooms: RoomGateway;
  tokens: TokenConfig;
  uid: string | null;
  input: unknown;
  now?: Date;
  // Test seam. Runs after reconcile and before the get-or-create transaction
  // so two joins can enter that transaction together. The callId path skips it.
  beforeTransaction?: () => Promise<void>;
}

export interface JoinCallResult {
  callId: string;
  url: string;
  token: string;
}

interface ChosenCall {
  callId: string;
  roomName: string;
}

export function parseJoinCallInput(
  input: unknown,
): { baseId: string; callId?: string } | null {
  if (!isRecord(input) || !isRecord(input.scope)) return null;
  if (input.scope.type !== "base") return null;
  if (!isSegment(input.scope.id)) return null;
  if (!("callId" in input) || input.callId === undefined) {
    return { baseId: input.scope.id };
  }
  if (!isSegment(input.callId)) return null;
  return { baseId: input.scope.id, callId: input.callId };
}

export async function joinCall(deps: JoinCallDeps): Promise<JoinCallResult> {
  const { db, rooms, tokens, uid, input } = deps;
  const now = deps.now ?? new Date();
  if (!uid) {
    throw new CallError("unauthenticated", "unauthenticated");
  }
  const parsed = parseJoinCallInput(input);
  if (!parsed) {
    throw new CallError("invalid-argument", "invalid-argument");
  }
  await assertMember(db, parsed.baseId, uid);
  const chosen = parsed.callId
    ? await loadLiveCall(db, parsed.baseId, parsed.callId)
    : await getOrCreateLiveCall(deps, parsed.baseId, uid, now);
  await rooms.createRoom(chosen.roomName);
  const token = await mintToken(db, tokens, uid, chosen.roomName);
  // One write, after the join has succeeded. A failure is logged and does
  // not change the result. The status trigger sends ring_cancel.
  try {
    await acceptRing(db, parsed.baseId, chosen.callId, uid);
  } catch {
    logger.error("joinCall ring accept failed");
  }
  return { callId: chosen.callId, url: tokens.url, token };
}

async function acceptRing(
  db: Firestore,
  baseId: string,
  callId: string,
  uid: string,
): Promise<void> {
  const ref = db.doc(`bases/${baseId}/calls/${callId}/rings/${uid}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists || snap.get("status") !== "ringing") return;
    tx.update(ref, {
      status: "accepted",
      endedReason: "answered",
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
}

async function assertMember(db: Firestore, baseId: string, uid: string): Promise<void> {
  const snap = await db.doc(`bases/${baseId}`).get();
  const members = snap.get("memberUids");
  const allowed = snap.exists && Array.isArray(members) && members.includes(uid);
  if (!allowed) {
    throw new CallError("permission-denied", "permission-denied");
  }
}

// Joining a specific call does not take the lock and does not reconcile.
async function loadLiveCall(
  db: Firestore,
  baseId: string,
  callId: string,
): Promise<ChosenCall> {
  const snap = await db.doc(`bases/${baseId}/calls/${callId}`).get();
  if (!snap.exists || snap.get("status") !== "live") {
    throw new CallError("failed-precondition", "call-ended");
  }
  const roomName = snap.get("roomName");
  if (typeof roomName !== "string" || roomName.length === 0) {
    throw new CallError("internal", "live-call-missing-room");
  }
  return { callId: snap.id, roomName };
}

async function getOrCreateLiveCall(
  deps: JoinCallDeps,
  baseId: string,
  uid: string,
  now: Date,
): Promise<ChosenCall> {
  const { db, rooms } = deps;
  const calls = db.collection(`bases/${baseId}/calls`);
  const liveQuery = calls.where("status", "==", "live").limit(1);
  await reconcileIfStale(rooms, liveQuery, now);
  if (deps.beforeTransaction) {
    await deps.beforeTransaction();
  }
  return db.runTransaction(async (tx) => {
    const lockRef = db.doc(`bases/${baseId}/locks/${LOCK_DOC_ID}`);
    // Read the lock even when it does not exist yet, then write it, so two
    // creates of the same doc contend. The live-call query decides create vs join.
    await tx.get(lockRef);
    const live = await tx.get(liveQuery);
    tx.set(lockRef, {
      schemaVersion: 1,
      touchedAt: FieldValue.serverTimestamp(),
    });
    if (!live.empty) {
      return chosenFrom(live.docs[0]);
    }
    const ref = calls.doc();
    const roomName = buildRoomName("base", baseId, ref.id);
    tx.set(ref, {
      schemaVersion: 1,
      status: "live",
      roomName,
      createdBy: uid,
      createdAt: FieldValue.serverTimestamp(),
      endedAt: null,
      endedReason: null,
    });
    return { callId: ref.id, roomName };
  });
}

// A live doc younger than the grace period is trusted. Its room may not be
// listed yet because createRoom runs after the doc is committed.
async function reconcileIfStale(
  rooms: RoomGateway,
  liveQuery: Query,
  now: Date,
): Promise<void> {
  const found = await liveQuery.get();
  if (found.empty) return;
  const doc = found.docs[0];
  const createdAt = doc.get("createdAt");
  if (!(createdAt instanceof Timestamp)) return;
  if (now.getTime() - createdAt.toMillis() <= RECONCILE_GRACE_MS) return;
  const roomName = doc.get("roomName");
  const exists =
    typeof roomName === "string" &&
    roomName.length > 0 &&
    (await rooms.roomExists(roomName));
  if (exists) return;
  // Re-read inside the transaction. A room_finished that landed after the
  // live query must keep its endedReason.
  await doc.ref.firestore.runTransaction(async (tx) => {
    const snap = await tx.get(doc.ref);
    if (!snap.exists || snap.get("status") !== "live") return;
    tx.update(doc.ref, {
      status: "ended",
      endedAt: FieldValue.serverTimestamp(),
      endedReason: "reconciled",
    });
  });
}

function chosenFrom(doc: QueryDocumentSnapshot): ChosenCall {
  const roomName = doc.get("roomName");
  if (typeof roomName !== "string" || roomName.length === 0) {
    throw new CallError("internal", "live-call-missing-room");
  }
  return { callId: doc.id, roomName };
}

async function mintToken(
  db: Firestore,
  tokens: TokenConfig,
  uid: string,
  roomName: string,
): Promise<string> {
  const profile = await db.doc(`users/${uid}`).get();
  const nickname = profile.get("nickname");
  const name = typeof nickname === "string" ? nickname : "";
  const access = new AccessToken(tokens.apiKey, tokens.apiSecret, {
    identity: uid,
    ttl: tokens.ttlSeconds,
  });
  // The constructor skips a falsy name, which would drop the empty-string fallback.
  access.name = name;
  access.addGrant({
    roomJoin: true,
    room: roomName,
    canPublish: true,
    // Camera added for video calls. SCREEN_SHARE is added in its own phase.
    canPublishSources: [TrackSource.MICROPHONE, TrackSource.CAMERA],
    canSubscribe: true,
    canPublishData: false,
  });
  return access.toJwt();
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

