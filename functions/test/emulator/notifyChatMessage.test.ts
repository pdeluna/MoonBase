import { Timestamp, type Firestore } from "firebase-admin/firestore";
import type {
  ChatMessage,
  ChatMessageSender,
} from "../../src/notifications/chatMessageSender";
import { CHAT_ANDROID_TTL_MS } from "../../src/notifications/chatMessageSender";
import {
  CHAT_MUTE_FOREVER,
  notifyChatMessage,
} from "../../src/notifications/notifyChatMessage";
import type { DeviceSendResult } from "../../src/notifications/sendToDevices";
import { clearFirestore, emulatorDb } from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CARA = "cara";
const OUTSIDER = "outsider";
const BASE = "base1";
const MSG = "msg1";
const CREATED_MS = 1_700_000_000_000;
const ALICE_TOKEN = "token-alice";
const BOB_TOKEN = "token-bob";
const CARA_TOKEN = "token-cara";
const OUTSIDER_TOKEN = "token-outsider";
const BOB_IOS_TOKEN = "token-bob-ios";

const db = emulatorDb();

class FakeSender implements ChatMessageSender {
  readonly calls: ChatMessage[][] = [];
  resultFor: (message: ChatMessage) => DeviceSendResult = () => ({ ok: true });

  async sendEach(messages: ChatMessage[]): Promise<DeviceSendResult[]> {
    this.calls.push(messages);
    return messages.map((message) => this.resultFor(message));
  }

  get messages(): ChatMessage[] {
    return this.calls.flat();
  }
}

function devicePath(uid: string, deviceId: string): string {
  return `users/${uid}/devices/${deviceId}`;
}

async function seedBase(members: string[], name: string | null = "Family"): Promise<void> {
  const data: Record<string, unknown> = {
    ownerUid: ALICE,
    memberUids: members,
    createdAt: Timestamp.fromMillis(CREATED_MS),
    schemaVersion: 1,
  };
  if (name !== null) data.name = name;
  await db.doc(`bases/${BASE}`).set(data);
}

async function seedUser(uid: string, nickname: string): Promise<void> {
  await db.doc(`users/${uid}`).set({
    nickname,
    themeMode: "light",
    createdAt: Timestamp.fromMillis(CREATED_MS),
    schemaVersion: 1,
  });
}

async function seedDevice(
  uid: string,
  deviceId: string,
  token: string,
  platform = "android",
): Promise<void> {
  await db.doc(devicePath(uid, deviceId)).set({
    platform,
    fcmToken: token,
    updatedAt: Timestamp.fromMillis(CREATED_MS),
    schemaVersion: 1,
  });
}

async function seedMessage(overrides: Record<string, unknown> = {}): Promise<void> {
  await db.doc(`bases/${BASE}/messages/${MSG}`).set({
    authorUid: ALICE,
    text: "hello",
    createdAt: Timestamp.fromMillis(CREATED_MS),
    schemaVersion: 1,
    mediaPaths: [],
    ...overrides,
  });
}

function androidMessage(token: string, deviceId: string, uid = BOB): ChatMessage {
  const title = "Family";
  const body = "Ada: hello";
  return {
    token,
    devicePath: devicePath(uid, deviceId),
    platform: "android",
    data: {
      type: "chat_message",
      baseId: BASE,
      messageId: MSG,
      baseName: "Family",
      senderName: "Ada",
      preview: "hello",
      recipientUid: uid,
      sentAtMs: String(CREATED_MS),
    },
    notification: { title, body },
    android: {
      priority: "high",
      ttl: CHAT_ANDROID_TTL_MS,
      notification: {
        channelId: "chat_messages_v1",
        tag: BASE,
        visibility: "private",
      },
    },
  };
}

function iosMessage(token: string, deviceId: string, uid = BOB): ChatMessage {
  const body = "Ada: hello";
  return {
    token,
    devicePath: devicePath(uid, deviceId),
    platform: "ios",
    data: {
      type: "chat_message",
      baseId: BASE,
      messageId: MSG,
      baseName: "Family",
      senderName: "Ada",
      preview: "hello",
      recipientUid: uid,
      sentAtMs: String(CREATED_MS),
    },
    notification: { title: "Family", body },
    apns: {
      headers: {
        "apns-push-type": "alert",
        "apns-priority": "10",
      },
      payload: {
        aps: {
          alert: { title: "Family", body },
          sound: "default",
          category: "CHAT_MESSAGE",
          "thread-id": BASE,
        },
      },
    },
  };
}

function dbWithFailingDelete(real: Firestore): Firestore {
  return new Proxy(real, {
    get(target, prop, receiver) {
      if (prop === "batch") {
        return () => {
          const batch = target.batch();
          return new Proxy(batch, {
            get(inner, key, innerReceiver) {
              if (key === "commit") {
                return () => Promise.reject(new Error("delete failed"));
              }
              const value = Reflect.get(inner, key, innerReceiver);
              return typeof value === "function" ? value.bind(inner) : value;
            },
          });
        };
      }
      const value = Reflect.get(target, prop, receiver);
      return typeof value === "function" ? value.bind(target) : value;
    },
  }) as Firestore;
}

beforeEach(async () => {
  await clearFirestore();
});

describe("notifyChatMessage", () => {
  test("the author is excluded", async () => {
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(ALICE, "phone", ALICE_TOKEN);
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages.map((message) => message.token)).toEqual([BOB_TOKEN]);
  });

  test("an outsider is excluded", async () => {
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await seedDevice(OUTSIDER, "phone", OUTSIDER_TOKEN);
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages.map((message) => message.token)).toEqual([BOB_TOKEN]);
  });

  test("Android and iOS devices each get the right shape", async () => {
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await seedDevice(BOB, "iphone", BOB_IOS_TOKEN, "ios");
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.calls).toHaveLength(1);
    expect(sender.messages).toHaveLength(2);
    expect(sender.messages).toEqual(
      expect.arrayContaining([
        androidMessage(BOB_TOKEN, "phone"),
        iosMessage(BOB_IOS_TOKEN, "iphone"),
      ]),
    );
    const android = sender.messages.find(
      (message) => message.platform === "android",
    );
    expect(android?.platform).toBe("android");
    if (android?.platform === "android") {
      expect(android.android.notification.tag).toBe(BASE);
      expect(android.android.notification.channelId).toBe("chat_messages_v1");
    }
  });

  test("a missing base name falls back to MoonBase", async () => {
    await seedBase([ALICE, BOB], null);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages).toHaveLength(1);
    expect(sender.messages[0].data.baseName).toBe("MoonBase");
  });

  test("a dead token is deleted", async () => {
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "unregistered", "token-unregistered");
    await seedDevice(BOB, "healthy", "token-healthy");
    const sender = new FakeSender();
    sender.resultFor = (message) => {
      if (message.token === "token-unregistered") {
        return { ok: false, code: "messaging/registration-token-not-registered" };
      }
      return { ok: true };
    };

    await notifyChatMessage(db, sender, BASE, MSG);

    expect((await db.doc(devicePath(BOB, "unregistered")).get()).exists).toBe(false);
    expect((await db.doc(devicePath(BOB, "healthy")).get()).exists).toBe(true);
  });

  test("an edit to a message sends nothing", async () => {
    // Production wiring is onDocumentCreated only. An edit updates the doc
    // without invoking notifyChatMessage again.
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);
    expect(sender.calls).toHaveLength(1);

    await db.doc(`bases/${BASE}/messages/${MSG}`).update({
      text: "edited",
      editedAt: Timestamp.fromMillis(CREATED_MS + 1),
    });

    expect(sender.calls).toHaveLength(1);
  });

  test("a second member also receives the push", async () => {
    await seedBase([ALICE, BOB, CARA]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await seedDevice(CARA, "phone", CARA_TOKEN);
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages.map((message) => message.token).sort()).toEqual([
      BOB_TOKEN,
      CARA_TOKEN,
    ]);
  });

  test("a failing delete after a send is logged and does not throw", async () => {
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();
    sender.resultFor = () => ({
      ok: false,
      code: "messaging/registration-token-not-registered",
    });

    await expect(
      notifyChatMessage(dbWithFailingDelete(db), sender, BASE, MSG),
    ).resolves.toBeUndefined();
    expect((await db.doc(devicePath(BOB, "phone")).get()).exists).toBe(true);
  });

  test("an active mute drops the recipient", async () => {
    await seedBase([ALICE, BOB, CARA]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await seedDevice(CARA, "phone", CARA_TOKEN);
    await db.doc(`bases/${BASE}/memberSettings/${BOB}`).set({
      chatMutedUntil: Timestamp.fromDate(
        new Date(Date.now() + 60 * 60 * 1000),
      ),
      updatedBy: BOB,
      updatedAt: Timestamp.fromMillis(CREATED_MS),
      schemaVersion: 1,
    });
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages.map((message) => message.token)).toEqual([CARA_TOKEN]);
  });

  test("an expired mute still receives the push", async () => {
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await db.doc(`bases/${BASE}/memberSettings/${BOB}`).set({
      chatMutedUntil: Timestamp.fromMillis(CREATED_MS),
      updatedBy: BOB,
      updatedAt: Timestamp.fromMillis(CREATED_MS),
      schemaVersion: 1,
    });
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages.map((message) => message.token)).toEqual([BOB_TOKEN]);
  });

  test("a mentioned member gets through a mute, with the mention body", async () => {
    await seedBase([ALICE, BOB, CARA]);
    await seedUser(ALICE, "Ada");
    await seedMessage({
      text: "@Bob hello",
      mentionUids: [BOB],
    });
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await seedDevice(CARA, "phone", CARA_TOKEN);
    await db.doc(`bases/${BASE}/memberSettings/${BOB}`).set({
      chatMutedUntil: Timestamp.fromDate(CHAT_MUTE_FOREVER),
      updatedBy: BOB,
      updatedAt: Timestamp.fromMillis(CREATED_MS),
      schemaVersion: 1,
    });
    await db.doc(`bases/${BASE}/memberSettings/${CARA}`).set({
      chatMutedUntil: Timestamp.fromDate(
        new Date(Date.now() + 60 * 60 * 1000),
      ),
      updatedBy: CARA,
      updatedAt: Timestamp.fromMillis(CREATED_MS),
      schemaVersion: 1,
    });
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages).toHaveLength(1);
    expect(sender.messages[0].token).toBe(BOB_TOKEN);
    expect(sender.messages[0].notification?.body).toBe("Ada mentioned you: @Bob hello");
    expect(sender.messages[0].data.preview).toBe("@Bob hello");
  });

  test("forever mute drops the recipient", async () => {
    await seedBase([ALICE, BOB]);
    await seedUser(ALICE, "Ada");
    await seedMessage();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await db.doc(`bases/${BASE}/memberSettings/${BOB}`).set({
      chatMutedUntil: Timestamp.fromDate(CHAT_MUTE_FOREVER),
      updatedBy: BOB,
      updatedAt: Timestamp.fromMillis(CREATED_MS),
      schemaVersion: 1,
    });
    const sender = new FakeSender();

    await notifyChatMessage(db, sender, BASE, MSG);

    expect(sender.messages).toHaveLength(0);
  });
});
