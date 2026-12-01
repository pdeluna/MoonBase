import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import type {
  CallAlertMessage,
  CallAlertSendResult,
  CallNotificationSender,
} from "../../src/notifications/callNotificationSender";
import { notifyCallStarted } from "../../src/notifications/notifyCallStarted";
import { clearFirestore, emulatorDb } from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CARA = "cara";
const BASE = "base1";
const CALL = "call1";
const ALICE_TOKEN = "token-alice";
const BOB_TOKEN = "token-bob";
const CARA_TOKEN = "token-cara";

const db = emulatorDb();

class FakeSender implements CallNotificationSender {
  readonly calls: CallAlertMessage[][] = [];
  resultFor: (message: CallAlertMessage) => CallAlertSendResult = () => ({ ok: true });

  async sendEach(messages: CallAlertMessage[]): Promise<CallAlertSendResult[]> {
    this.calls.push(messages);
    return messages.map((message) => this.resultFor(message));
  }

  get messages(): CallAlertMessage[] {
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
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  };
  if (name !== null) data.name = name;
  await db.doc(`bases/${BASE}`).set(data);
}

async function seedCall(status = "live", createdBy: string = ALICE): Promise<void> {
  await db.doc(`bases/${BASE}/calls/${CALL}`).set({
    schemaVersion: 1,
    status,
    roomName: `base:${BASE}:${CALL}`,
    createdBy,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    endedAt: null,
    endedReason: null,
  });
}

async function seedUser(uid: string, nickname: string): Promise<void> {
  await db.doc(`users/${uid}`).set({
    nickname,
    themeMode: "light",
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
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
    updatedAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  });
}

async function seedSettings(uid: string, callStartedMuted: boolean): Promise<void> {
  await db.doc(`bases/${BASE}/memberSettings/${uid}`).set({
    callStartedMuted,
    updatedBy: uid,
    updatedAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  });
}

function alert(token: string, deviceId: string, body: string, uid = BOB): CallAlertMessage {
  return {
    token,
    devicePath: devicePath(uid, deviceId),
    notification: { title: "Family", body },
    data: { type: "call_started", baseId: BASE, callId: CALL },
    android: {
      priority: "high",
      ttl: 300000,
      notification: {
        channelId: "call_activity",
        tag: CALL,
        visibility: "private",
      },
    },
  };
}

// Commit rejects. Reads and the batch's delete() calls still hit the emulator.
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

describe("notifyCallStarted", () => {
  test("the starter is excluded", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(ALICE, "phone", ALICE_TOKEN);
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.messages.map((message) => message.token)).toEqual([BOB_TOKEN]);
  });

  test("a muted member gets nothing", async () => {
    await seedBase([ALICE, BOB, CARA]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedSettings(BOB, true);
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await seedDevice(CARA, "phone", CARA_TOKEN);
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.messages.map((message) => message.token)).toEqual([CARA_TOKEN]);
  });

  test("a missing settings doc means included", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.messages).toHaveLength(1);
    expect(sender.messages[0].token).toBe(BOB_TOKEN);
  });

  test("the payload matches exactly", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.calls).toHaveLength(1);
    expect(sender.messages).toEqual([alert(BOB_TOKEN, "phone", "Ada started a call")]);
  });

  test("a dead token deletes only its device doc", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(ALICE, "phone", ALICE_TOKEN);
    await seedDevice(BOB, "unregistered", "token-unregistered");
    await seedDevice(BOB, "invalid", "token-invalid");
    await seedDevice(BOB, "healthy", "token-healthy");
    const sender = new FakeSender();
    sender.resultFor = (message) => {
      if (message.token === "token-unregistered") {
        return { ok: false, code: "messaging/registration-token-not-registered" };
      }
      if (message.token === "token-invalid") {
        return { ok: false, code: "messaging/invalid-registration-token" };
      }
      return { ok: true };
    };

    await notifyCallStarted(db, sender, BASE, CALL);

    expect((await db.doc(devicePath(BOB, "unregistered")).get()).exists).toBe(false);
    expect((await db.doc(devicePath(BOB, "invalid")).get()).exists).toBe(false);
    expect((await db.doc(devicePath(BOB, "healthy")).get()).exists).toBe(true);
    expect((await db.doc(devicePath(ALICE, "phone")).get()).exists).toBe(true);
  });

  test("a temporary error deletes nothing", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();
    sender.resultFor = () => ({ ok: false, code: "messaging/server-unavailable" });

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.calls).toHaveLength(1);
    expect((await db.doc(devicePath(BOB, "phone")).get()).exists).toBe(true);
  });

  test("no devices means no sendEach call", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(ALICE, "phone", ALICE_TOKEN);
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.calls).toHaveLength(0);
  });

  test("a non-live status, a missing base, or a blank base name sends nothing", async () => {
    const sender = new FakeSender();

    await seedBase([ALICE, BOB]);
    await seedCall("ended");
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await notifyCallStarted(db, sender, BASE, CALL);

    await clearFirestore();
    await seedCall();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await notifyCallStarted(db, sender, BASE, CALL);

    await clearFirestore();
    await seedBase([ALICE, BOB], "");
    await seedCall();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.calls).toHaveLength(0);
  });

  test("the nickname fallback works", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.messages[0].notification.body).toBe("Someone started a call");
  });

  test("two devices for one recipient produce two messages", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(BOB, "phone", "token-phone");
    await seedDevice(BOB, "tablet", "token-tablet");
    await seedDevice(BOB, "ios", "token-ios", "ios");
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.calls).toHaveLength(1);
    expect(sender.messages.map((message) => message.token).sort()).toEqual([
      "token-phone",
      "token-tablet",
    ]);
  });

  test("a failing delete after a send is logged and doesn't throw", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(BOB, "phone", BOB_TOKEN);
    const sender = new FakeSender();
    sender.resultFor = () => ({
      ok: false,
      code: "messaging/registration-token-not-registered",
    });
    const errorSpy = jest.spyOn(logger, "error").mockImplementation(() => {});
    try {
      await expect(
        notifyCallStarted(dbWithFailingDelete(db), sender, BASE, CALL),
      ).resolves.toBeUndefined();

      expect(errorSpy).toHaveBeenCalledWith("notifyCallStarted delete failed count=1");
      expect(errorSpy.mock.calls.flat().join(" ")).not.toContain(BOB_TOKEN);
      expect((await db.doc(devicePath(BOB, "phone")).get()).exists).toBe(true);
    } finally {
      errorSpy.mockRestore();
    }
  });

  test("501 device docs are sent in two sendEach calls", async () => {
    await seedBase([ALICE, BOB]);
    await seedCall();
    await seedUser(ALICE, "Ada");
    let batch = db.batch();
    let pending = 0;
    for (let i = 0; i < 501; i += 1) {
      batch.set(db.doc(devicePath(BOB, `d${i}`)), {
        platform: "android",
        fcmToken: `token-${i}`,
        updatedAt: Timestamp.fromMillis(1_700_000_000_000),
        schemaVersion: 1,
      });
      pending += 1;
      if (pending === 400) {
        await batch.commit();
        batch = db.batch();
        pending = 0;
      }
    }
    if (pending > 0) await batch.commit();
    const sender = new FakeSender();

    await notifyCallStarted(db, sender, BASE, CALL);

    expect(sender.calls.map((chunk) => chunk.length)).toEqual([500, 1]);
  });
});
