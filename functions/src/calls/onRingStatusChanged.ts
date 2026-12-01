import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { sendToDevices, type DeviceSender } from "../notifications/sendToDevices";

export const RING_CANCEL_TTL_MS = 30_000;

export type RingCancelReason = "answered" | "cancelled" | "call_ended";

// Data-only. devicePath is not part of the payload.
export interface RingCancelMessage {
  token: string;
  devicePath: string;
  data: {
    type: "ring_cancel";
    baseId: string;
    callId: string;
    expiresAt: string;
    reason?: RingCancelReason;
  };
  android: {
    priority: "high";
    ttl: 30000;
  };
}

// Sends ring_cancel when a ring leaves status ringing and its expiresAt is
// still ahead of now. The payload carries that expiresAt, so a late cancel
// names the ring it ends. A missing or already-due expiresAt sends nothing.
// reason is copied only when the after doc's endedReason is one of the three
// known values. Anything else still sends, and omits reason.
export async function onRingStatusChanged(
  db: Firestore,
  sender: DeviceSender<RingCancelMessage>,
  baseId: string,
  callId: string,
  targetUid: string,
  beforeStatus: unknown,
  afterStatus: unknown,
  beforeExpiresAt: unknown,
  afterEndedReason: unknown,
): Promise<void> {
  if (beforeStatus !== "ringing" || afterStatus === "ringing") return;
  const expiresAtMs = beforeExpiresAt instanceof Timestamp ? beforeExpiresAt.toMillis() : null;
  if (expiresAtMs == null || expiresAtMs <= Date.now()) return;
  const reason = ringCancelReason(afterEndedReason);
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
      data: {
        type: "ring_cancel",
        baseId,
        callId,
        expiresAt: String(expiresAtMs),
        ...(reason ? { reason } : {}),
      },
      android: { priority: "high", ttl: RING_CANCEL_TTL_MS },
    });
  }
  await sendToDevices(db, sender, messages, "ringCancel");
}

function ringCancelReason(value: unknown): RingCancelReason | null {
  if (value === "answered" || value === "cancelled" || value === "call_ended") return value;
  return null;
}
