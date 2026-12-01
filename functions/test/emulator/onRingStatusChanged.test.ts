import { Timestamp } from "firebase-admin/firestore";
import {
  onRingStatusChanged,
  type RingCancelMessage,
} from "../../src/calls/onRingStatusChanged";
import type { DeviceSendResult } from "../../src/notifications/sendToDevices";
import { clearFirestore, emulatorDb } from "./helpers";

const BOB = "bob";
const BASE = "base1";
const CALL = "call1";

const db = emulatorDb();

class FakeSender {
  readonly calls: RingCancelMessage[][] = [];

  async sendEach(messages: RingCancelMessage[]): Promise<DeviceSendResult[]> {
    this.calls.push(messages);
    return messages.map(() => ({ ok: true }));
  }

  get messages(): RingCancelMessage[] {
    return this.calls.flat();
  }
}

function devicePath(deviceId: string): string {
  return `users/${BOB}/devices/${deviceId}`;
}

async function seedDevice(deviceId: string, token: string, platform = "android"): Promise<void> {
  await db.doc(devicePath(deviceId)).set({
    platform,
    fcmToken: token,
    updatedAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  });
}

function stillRinging(): Timestamp {
  return Timestamp.fromMillis(Date.now() + 30_000);
}

function cancelMessage(
  token: string,
  deviceId: string,
  expiresAtMs: number,
  reason?: "answered" | "cancelled" | "call_ended",
): RingCancelMessage {
  return {
    token,
    devicePath: devicePath(deviceId),
    data: {
      type: "ring_cancel",
      baseId: BASE,
      callId: CALL,
      expiresAt: String(expiresAtMs),
      ...(reason ? { reason } : {}),
    },
    android: { priority: "high", ttl: 30000 },
  };
}

beforeEach(async () => {
  await clearFirestore();
});

describe("onRingStatusChanged", () => {
  test("ringing to accepted sends ring_cancel", async () => {
    await seedDevice("phone", "token-phone");
    await seedDevice("tablet", "token-tablet");
    await seedDevice("ios", "token-ios", "ios");
    const sender = new FakeSender();
    const expiresAt = stillRinging();

    await onRingStatusChanged(
      db, sender, BASE, CALL, BOB, "ringing", "accepted", expiresAt, "answered",
    );

    expect(sender.calls).toHaveLength(1);
    expect(sender.messages).toHaveLength(2);
    expect(sender.messages).toEqual(
      expect.arrayContaining([
        cancelMessage("token-phone", "phone", expiresAt.toMillis(), "answered"),
        cancelMessage("token-tablet", "tablet", expiresAt.toMillis(), "answered"),
      ]),
    );
  });

  test("ringing to cancelled sends the before expiresAt and reason", async () => {
    await seedDevice("phone", "token-phone");
    const sender = new FakeSender();
    const expiresAt = stillRinging();

    await onRingStatusChanged(
      db, sender, BASE, CALL, BOB, "ringing", "cancelled", expiresAt, "cancelled",
    );

    expect(sender.messages).toEqual([
      cancelMessage("token-phone", "phone", expiresAt.toMillis(), "cancelled"),
    ]);
    expect(sender.messages[0].data.expiresAt).toBe(String(expiresAt.toMillis()));
  });

  test("call_ended is sent as reason", async () => {
    await seedDevice("phone", "token-phone");
    const sender = new FakeSender();
    const expiresAt = stillRinging();

    await onRingStatusChanged(
      db, sender, BASE, CALL, BOB, "ringing", "cancelled", expiresAt, "call_ended",
    );

    expect(sender.messages).toEqual([
      cancelMessage("token-phone", "phone", expiresAt.toMillis(), "call_ended"),
    ]);
  });

  test("a missing endedReason still sends and omits reason", async () => {
    await seedDevice("phone", "token-phone");
    const sender = new FakeSender();
    const expiresAt = stillRinging();

    await onRingStatusChanged(
      db, sender, BASE, CALL, BOB, "ringing", "cancelled", expiresAt, undefined,
    );

    expect(sender.messages).toEqual([
      cancelMessage("token-phone", "phone", expiresAt.toMillis()),
    ]);
    expect(sender.messages[0].data).not.toHaveProperty("reason");
  });

  test("changing an expired ringing doc to cancelled sends nothing", async () => {
    await seedDevice("phone", "token-phone");
    const sender = new FakeSender();

    await onRingStatusChanged(
      db,
      sender,
      BASE,
      CALL,
      BOB,
      "ringing",
      "cancelled",
      Timestamp.fromMillis(Date.now() - 1),
      "cancelled",
    );

    expect(sender.calls).toEqual([]);
  });

  test("other updates send nothing", async () => {
    await seedDevice("phone", "token-phone");
    const sender = new FakeSender();
    const expiresAt = stillRinging();

    await onRingStatusChanged(
      db, sender, BASE, CALL, BOB, "ringing", "ringing", expiresAt, "answered",
    );
    await onRingStatusChanged(
      db, sender, BASE, CALL, BOB, "accepted", "cancelled", expiresAt, "cancelled",
    );
    await onRingStatusChanged(
      db, sender, BASE, CALL, BOB, "cancelled", "accepted", expiresAt, "answered",
    );

    expect(sender.calls).toEqual([]);
  });
});
