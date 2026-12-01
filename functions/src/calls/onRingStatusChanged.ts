import type { Firestore } from "firebase-admin/firestore";
import { sendToDevices, type DeviceSender } from "../notifications/sendToDevices";

export const RING_CANCEL_TTL_MS = 30_000;

// Data-only. devicePath is not part of the payload.
export interface RingCancelMessage {
  token: string;
  devicePath: string;
  data: {
    type: "ring_cancel";
    baseId: string;
    callId: string;
  };
  android: {
    priority: "high";
    ttl: 30000;
  };
}

// Sends ring_cancel when a ring leaves status ringing. Any other update,
// including ringing to ringing, sends nothing.
export async function onRingStatusChanged(
  db: Firestore,
  sender: DeviceSender<RingCancelMessage>,
  baseId: string,
  callId: string,
  targetUid: string,
  beforeStatus: unknown,
  afterStatus: unknown,
): Promise<void> {
  if (beforeStatus !== "ringing" || afterStatus === "ringing") return;
  const devices = await db
    .collection(`users/${targetUid}/devices`)
    .where("platform", "==", "android")
    .get();
  const messages: RingCancelMessage[] = [];
  for (const device of devices.docs) {
    const token = device.get("fcmToken");
    if (typeof token !== "string" || token.length === 0) continue;
    messages.push({
      token,
      devicePath: device.ref.path,
      data: { type: "ring_cancel", baseId, callId },
      android: { priority: "high", ttl: RING_CANCEL_TTL_MS },
    });
  }
  await sendToDevices(db, sender, messages, "ringCancel");
}
