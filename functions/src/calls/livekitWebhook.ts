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
  return { status: 200 };
}
