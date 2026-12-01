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

function cancelMessage(token: string, deviceId: string): RingCancelMessage {
  return {
    token,
    devicePath: devicePath(deviceId),
    data: { type: "ring_cancel", baseId: BASE, callId: CALL },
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

    await onRingStatusChanged(db, sender, BASE, CALL, BOB, "ringing", "accepted");

    expect(sender.calls).toHaveLength(1);
    expect(sender.messages).toHaveLength(2);
    expect(sender.messages).toEqual(
      expect.arrayContaining([
        cancelMessage("token-phone", "phone"),
        cancelMessage("token-tablet", "tablet"),
      ]),
    );
  });

  test("ringing to cancelled sends ring_cancel", async () => {
    await seedDevice("phone", "token-phone");
    const sender = new FakeSender();

    await onRingStatusChanged(db, sender, BASE, CALL, BOB, "ringing", "cancelled");

    expect(sender.messages).toEqual([cancelMessage("token-phone", "phone")]);
  });

  test("other updates send nothing", async () => {
    await seedDevice("phone", "token-phone");
    const sender = new FakeSender();

    await onRingStatusChanged(db, sender, BASE, CALL, BOB, "ringing", "ringing");
    await onRingStatusChanged(db, sender, BASE, CALL, BOB, "accepted", "cancelled");
    await onRingStatusChanged(db, sender, BASE, CALL, BOB, "cancelled", "accepted");

    expect(sender.calls).toEqual([]);
  });
});
