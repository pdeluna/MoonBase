import {
  FieldValue,
  Timestamp,
  type DocumentReference,
  type Firestore,
} from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { isSegment } from "./ids";
import { CallError } from "./joinCall";
import type { RoomGateway } from "./roomGateway";
import { sendToDevices, type DeviceSender } from "../notifications/sendToDevices";

export const RING_TTL_MS = 30_000;
export const RING_ALL_COOLDOWN_MS = 2 * 60 * 1000;
export const RING_LIMIT = 3;

const FALLBACK_CALLER_NAME = "Someone";

export type RingOutcome = "ringing" | "already_ringing" | "limit_reached" | "cancelled";

export interface RingTargetResult {
  uid: string;
  outcome: RingOutcome;
  devices: number;
}

export interface RingCallResult {
  targets: RingTargetResult[];
}

// Data-only. The app draws the ring. devicePath is not part of the payload.
export interface RingMessage {
  token: string;
  devicePath: string;
  data: {
    type: "ring";
    baseId: string;
    callId: string;
    callerName: string;
    baseName: string;
    expiresAt: string;
  };
  android: {
    priority: "high";
    ttl: 30000;
  };
}

export interface RingCallDeps {
  db: Firestore;
  rooms: RoomGateway;
  sender: DeviceSender<RingMessage>;
  uid: string | null;
  input: unknown;
  now?: Date;
}

interface ParsedRingCall {
  baseId: string;
  callId: string;
  action: "ring" | "cancel";
  target: { kind: "member"; uid: string } | { kind: "base" };
}

interface BaseView {
  memberUids: unknown;
  name: unknown;
}

// Who may ring. A later owner setting changes this function.
export function canRing(
  base: { memberUids: unknown },
  callerUid: string,
  participants: readonly string[],
): boolean {
  const members = base.memberUids;
  const isMember = Array.isArray(members) && members.includes(callerUid);
  return isMember && participants.includes(callerUid);
}

export function parseRingCallInput(input: unknown): ParsedRingCall | null {
  if (!isRecord(input) || !isRecord(input.scope) || !isRecord(input.target)) return null;
  if (input.scope.type !== "base" || !isSegment(input.scope.id)) return null;
  if (!isSegment(input.callId)) return null;
  if (input.action !== "ring" && input.action !== "cancel") return null;
  if (input.target.kind === "base") {
    return {
      baseId: input.scope.id,
      callId: input.callId,
      action: input.action,
      target: { kind: "base" },
    };
  }
  if (input.target.kind === "member" && isSegment(input.target.uid)) {
    return {
      baseId: input.scope.id,
      callId: input.callId,
      action: input.action,
      target: { kind: "member", uid: input.target.uid },
    };
  }
  return null;
}

export async function ringCall(deps: RingCallDeps): Promise<RingCallResult> {
  const now = deps.now ?? new Date();
  const callerUid = deps.uid;
  if (!callerUid) {
    throw new CallError("unauthenticated", "unauthenticated");
  }
  const parsed = parseRingCallInput(deps.input);
  if (!parsed) {
    throw new CallError("invalid-argument", "invalid-argument");
  }

  const callRef = deps.db.doc(`bases/${parsed.baseId}/calls/${parsed.callId}`);
  const [baseSnap, callSnap] = await Promise.all([
    deps.db.doc(`bases/${parsed.baseId}`).get(),
    callRef.get(),
  ]);
  const base: BaseView = {
    memberUids: baseSnap.get("memberUids"),
    name: baseSnap.get("name"),
  };
  const members = base.memberUids;
  if (!Array.isArray(members) || !members.includes(callerUid)) {
    throw new CallError("permission-denied", "permission-denied");
  }
  if (!callSnap.exists || callSnap.get("status") !== "live") {
    throw new CallError("failed-precondition", "call-ended");
  }
  const roomName = callSnap.get("roomName");
  if (typeof roomName !== "string" || roomName.length === 0) {
    throw new CallError("internal", "live-call-missing-room");
  }
  const participants = await deps.rooms.listParticipantIdentities(roomName);
  if (!canRing(base, callerUid, participants)) {
    throw new CallError("permission-denied", "permission-denied");
  }

  if (parsed.action === "cancel") {
    return cancelRings(deps.db, parsed);
  }
  return startRings(deps, parsed, base, participants, callerUid, now, callRef);
}

async function startRings(
  deps: RingCallDeps,
  parsed: ParsedRingCall,
  base: BaseView,
  participants: readonly string[],
  callerUid: string,
  now: Date,
  callRef: DocumentReference,
): Promise<RingCallResult> {
  const inRoom = new Set(participants);
  const members = memberList(base.memberUids);
  let targets: string[];
  if (parsed.target.kind === "member") {
    if (!members.includes(parsed.target.uid)) {
      throw new CallError("invalid-argument", "invalid-argument");
    }
    if (parsed.target.uid === callerUid || inRoom.has(parsed.target.uid)) {
      throw new CallError("failed-precondition", "not-a-ring-target");
    }
    targets = [parsed.target.uid];
  } else {
    targets = members.filter((uid) => uid !== callerUid && !inRoom.has(uid));
    // Commit the cooldown before any ring doc, so two ring-alls cannot both pass.
    await claimRingAll(deps.db, callRef, now);
  }

  const outcomes: Array<Exclude<RingOutcome, "cancelled">> = [];
  for (const targetUid of targets) {
    outcomes.push(
      await ringOne(deps.db, parsed.baseId, parsed.callId, callerUid, targetUid, now),
    );
  }

  const expiresAtMs = now.getTime() + RING_TTL_MS;
  const messages: RingMessage[] = [];
  const deviceCounts = new Map<string, number>();
  const ringing = targets.filter((_, index) => outcomes[index] === "ringing");
  if (ringing.length > 0) {
    const callerName = await readCallerName(deps.db, callerUid);
    const baseName = typeof base.name === "string" ? base.name.trim() : "";
    for (const targetUid of ringing) {
      const built = await ringMessages(
        deps.db,
        targetUid,
        parsed.baseId,
        parsed.callId,
        callerName,
        baseName,
        expiresAtMs,
      );
      deviceCounts.set(targetUid, built.length);
      messages.push(...built);
    }
  }

  try {
    await sendToDevices(deps.db, deps.sender, messages, "ringCall");
  } catch {
    // The ring docs are already written. Failing the callable would make a
    // retry come back already_ringing and never send.
    logger.error("ringCall send failed");
  }

  return {
    targets: targets.map((uid, index) => ({
      uid,
      outcome: outcomes[index],
      devices: deviceCounts.get(uid) ?? 0,
    })),
  };
}

async function claimRingAll(
  db: Firestore,
  callRef: DocumentReference,
  now: Date,
): Promise<void> {
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(callRef);
    if (!snap.exists || snap.get("status") !== "live") {
      throw new CallError("failed-precondition", "call-ended");
    }
    const last = snap.get("lastRingAllAt");
    if (last instanceof Timestamp && now.getTime() - last.toMillis() < RING_ALL_COOLDOWN_MS) {
      throw new CallError("resource-exhausted", "ring-all-cooldown");
    }
    tx.update(callRef, { lastRingAllAt: Timestamp.fromDate(now) });
  });
}

async function ringOne(
  db: Firestore,
  baseId: string,
  callId: string,
  callerUid: string,
  targetUid: string,
  now: Date,
): Promise<Exclude<RingOutcome, "cancelled">> {
  const ref = db.doc(`bases/${baseId}/calls/${callId}/rings/${targetUid}`);
  const expiresAt = Timestamp.fromMillis(now.getTime() + RING_TTL_MS);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const storedCount = snap.get("ringCount");
    const ringCount = typeof storedCount === "number" ? storedCount : 0;
    const expires = snap.get("expiresAt");
    const stillRinging =
      snap.exists &&
      snap.get("status") === "ringing" &&
      expires instanceof Timestamp &&
      expires.toMillis() > now.getTime();
    if (stillRinging) return "already_ringing";
    if (ringCount >= RING_LIMIT) return "limit_reached";
    const createdAt = snap.get("createdAt");
    tx.set(ref, {
      ringerUid: callerUid,
      status: "ringing",
      ringCount: ringCount + 1,
      createdAt: createdAt instanceof Timestamp ? createdAt : FieldValue.serverTimestamp(),
      expiresAt,
      updatedAt: FieldValue.serverTimestamp(),
      schemaVersion: 1,
    });
    return "ringing";
  });
}

async function ringMessages(
  db: Firestore,
  targetUid: string,
  baseId: string,
  callId: string,
  callerName: string,
  baseName: string,
  expiresAtMs: number,
): Promise<RingMessage[]> {
  const devices = await db
    .collection(`users/${targetUid}/devices`)
    .where("platform", "==", "android")
    .get();
  const messages: RingMessage[] = [];
  for (const device of devices.docs) {
    const token = device.get("fcmToken");
    if (typeof token !== "string" || token.length === 0) continue;
    messages.push({
      token,
      devicePath: device.ref.path,
      data: {
        type: "ring",
        baseId,
        callId,
        callerName,
        baseName,
        expiresAt: String(expiresAtMs),
      },
      android: { priority: "high", ttl: RING_TTL_MS },
    });
  }
  return messages;
}

// Cancel does not re-apply the "not in the room" filter. kind base is every
// ring still marked ringing. The status trigger sends ring_cancel.
async function cancelRings(db: Firestore, parsed: ParsedRingCall): Promise<RingCallResult> {
  const uids =
    parsed.target.kind === "member"
      ? [parsed.target.uid]
      : await ringingUids(db, parsed.baseId, parsed.callId);
  const targets: RingTargetResult[] = [];
  for (const uid of uids) {
    const cancelled = await cancelOne(db, parsed.baseId, parsed.callId, uid);
    if (!cancelled) continue;
    targets.push({ uid, outcome: "cancelled", devices: 0 });
  }
  return { targets };
}

async function ringingUids(db: Firestore, baseId: string, callId: string): Promise<string[]> {
  const snaps = await db
    .collection(`bases/${baseId}/calls/${callId}/rings`)
    .where("status", "==", "ringing")
    .get();
  return snaps.docs.map((doc) => doc.id).sort();
}

async function cancelOne(
  db: Firestore,
  baseId: string,
  callId: string,
  targetUid: string,
): Promise<boolean> {
  const ref = db.doc(`bases/${baseId}/calls/${callId}/rings/${targetUid}`);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists || snap.get("status") !== "ringing") return false;
    tx.update(ref, {
      status: "cancelled",
      endedReason: "cancelled",
      updatedAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
}

async function readCallerName(db: Firestore, callerUid: string): Promise<string> {
  const snap = await db.doc(`users/${callerUid}`).get();
  const nickname = snap.get("nickname");
  if (typeof nickname !== "string") return FALLBACK_CALLER_NAME;
  const trimmed = nickname.trim();
  return trimmed.length > 0 ? trimmed : FALLBACK_CALLER_NAME;
}

function memberList(memberUids: unknown): string[] {
  if (!Array.isArray(memberUids)) return [];
  const members: string[] = [];
  const seen = new Set<string>();
  for (const uid of memberUids) {
    if (typeof uid !== "string" || uid.length === 0 || seen.has(uid)) continue;
    seen.add(uid);
    members.push(uid);
  }
  return members;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

