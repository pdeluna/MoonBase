import { Timestamp } from "firebase-admin/firestore";
import {
  LOCATION_REQUEST_ANDROID_TTL_MS,
  type LocationRequestMessage,
  type LocationRequestSender,
} from "../../src/notifications/locationRequestSender";
import { notifyLocationRequest } from "../../src/notifications/notifyLocationRequest";
import type { DeviceSendResult } from "../../src/notifications/sendToDevices";
import { CHAT_MUTE_FOREVER } from "../../src/notifications/notifyChatMessage";
import { clearFirestore, emulatorDb } from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CARA = "cara";
const BASE = "base1";
const ASKED_MS = 1_700_000_000_000;

const db = emulatorDb();

class FakeSender implements LocationRequestSender {
  readonly messages: LocationRequestMessage[] = [];

  async sendEach(messages: LocationRequestMessage[]): Promise<DeviceSendResult[]> {
    this.messages.push(...messages);
    return messages.map(() => ({ ok: true }));
  }
}

async function seed(): Promise<void> {
  await db.doc(`bases/${BASE}`).set({
    ownerUid: ALICE,
    memberUids: [ALICE, BOB, CARA],
    name: "Family",
    schemaVersion: 1,
  });
  await db.doc(`users/${ALICE}`).set({
    nickname: "Ada",
    schemaVersion: 1,
  });
  await db.doc(`bases/${BASE}/locations/${BOB}`).set({
    lat: 1,
    lng: 2,
    accuracyM: 10,
    capturedAt: Timestamp.fromMillis(ASKED_MS),
    updatedAt: Timestamp.fromMillis(ASKED_MS),
    liveUntil: Timestamp.fromMillis(ASKED_MS + 60 * 60 * 1000),
    schemaVersion: 1,
  });
  await db.doc(`bases/${BASE}/memberSettings/${BOB}`).set({
    chatMutedUntil: Timestamp.fromDate(CHAT_MUTE_FOREVER),
    schemaVersion: 1,
  });
  await db.doc(`users/${BOB}/devices/phone`).set({
    platform: "android",
    fcmToken: "token-bob",
    schemaVersion: 1,
  });
  await db.doc(`users/${CARA}/devices/phone`).set({
    platform: "android",
    fcmToken: "token-cara",
    schemaVersion: 1,
  });
  await db.doc(`users/${ALICE}/devices/phone`).set({
    platform: "android",
    fcmToken: "token-alice",
    schemaVersion: 1,
  });
}

describe("notifyLocationRequest", () => {
  beforeEach(async () => {
    await clearFirestore();
    await seed();
  });

  test("a live member still gets the push, and someone not sharing does not", async () => {
    const sender = new FakeSender();
    const askedAt = Timestamp.fromMillis(ASKED_MS);
    await notifyLocationRequest(db, sender, BASE, ALICE, undefined, askedAt);

    expect(sender.messages).toHaveLength(1);
    const message = sender.messages[0];
    expect(message.data.recipientUid).toBe(BOB);
    expect(message.data.type).toBe("location_request");
    expect(message.notification.body).toBe(
      "Ada asked where everyone is. Tap to update.",
    );
    if (message.platform === "android") {
      expect(message.android.notification.channelId).toBe("location_requests_v1");
      expect(message.android.ttl).toBe(LOCATION_REQUEST_ANDROID_TTL_MS);
    }
  });

  test("an orphan location doc for a non-member gets no message", async () => {
    await db.doc(`bases/${BASE}/locations/gone`).set({
      lat: 1,
      lng: 2,
      accuracyM: 10,
      capturedAt: Timestamp.fromMillis(ASKED_MS),
      updatedAt: Timestamp.fromMillis(ASKED_MS),
      schemaVersion: 1,
    });
    await db.doc("users/gone/devices/phone").set({
      platform: "android",
      fcmToken: "token-gone",
      schemaVersion: 1,
    });

    const sender = new FakeSender();
    await notifyLocationRequest(
      db,
      sender,
      BASE,
      ALICE,
      undefined,
      Timestamp.fromMillis(ASKED_MS),
    );

    expect(sender.messages.map((message) => message.data.recipientUid)).toEqual([BOB]);
  });

  test("the same requestedAt does not send again", async () => {
    const sender = new FakeSender();
    const askedAt = Timestamp.fromMillis(ASKED_MS);
    await notifyLocationRequest(db, sender, BASE, ALICE, askedAt, askedAt);
    expect(sender.messages).toHaveLength(0);
  });
});
