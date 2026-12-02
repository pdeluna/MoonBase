import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { WebhookReceiver } from "livekit-server-sdk";
import type { RoomGateway } from "./roomGateway";
import { parseRoomName } from "./roomName";

export interface LivekitWebhookDeps {
  db: Firestore;
  rooms: RoomGateway;
  apiKey: string;
  apiSecret: string;
  method: string;
  rawBody: string;
  authorization?: string;
}

export async function handleLivekitWebhook(
  deps: LivekitWebhookDeps,
): Promise<{ status: number }> {
  if (deps.method !== "POST") {
    return { status: 405 };
  }
  let event;
  try {
    const receiver = new WebhookReceiver(deps.apiKey, deps.apiSecret);
    event = await receiver.receive(deps.rawBody, deps.authorization);
  } catch {
    return { status: 401 };
  }
  if (event.event !== "room_finished") {
    return { status: 200 };
  }
  const roomName = event.room?.name;
  if (!roomName) return { status: 200 };
  const parsed = parseRoomName(roomName);
  if (!parsed || parsed.scopeType !== "base") return { status: 200 };
  // room_finished can arrive after the same room name was created again.
  if (await deps.rooms.roomExists(roomName)) return { status: 200 };

  const ref = deps.db.doc(`bases/${parsed.scopeId}/calls/${parsed.callId}`);
  await deps.db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists || snap.get("status") !== "live") return;
    tx.update(ref, {
      status: "ended",
      endedAt: FieldValue.serverTimestamp(),
      endedReason: "room_finished",
    });
  });
  // Also runs when the call was already ended, so a retry can finish a
  // ring cancel that failed after the call write.
  await cancelRingingRings(deps.db, parsed.scopeId, parsed.callId);
  return { status: 200 };
}

const RING_CANCEL_BATCH = 500;

async function cancelRingingRings(
  db: Firestore,
  baseId: string,
  callId: string,
): Promise<void> {
  const snaps = await db
    .collection(`bases/${baseId}/calls/${callId}/rings`)
    .where("status", "==", "ringing")
    .get();
  for (let start = 0; start < snaps.docs.length; start += RING_CANCEL_BATCH) {
    const chunk = snaps.docs.slice(start, start + RING_CANCEL_BATCH);
    const batch = db.batch();
    for (const ring of chunk) {
      batch.update(ring.ref, {
        status: "cancelled",
        endedReason: "call_ended",
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
}
