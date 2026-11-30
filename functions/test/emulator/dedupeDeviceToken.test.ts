import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { dedupeDeviceToken } from "../../src/notifications/dedupeDeviceToken";
import { clearFirestore, emulatorDb } from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const TOKEN = "token-shared";
const OTHER = "token-other";

const db = emulatorDb();

function devicePath(uid: string, deviceId: string): string {
  return `users/${uid}/devices/${deviceId}`;
}

function deviceDoc(token: string) {
  return {
    platform: "android",
    fcmToken: token,
    updatedAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  };
}

function countingDb(real: Firestore): { db: Firestore; queries: () => number } {
  let queries = 0;
  const wrapped = new Proxy(real, {
    get(target, prop, receiver) {
      if (prop === "collectionGroup") {
        return (collectionId: string) => {
          queries += 1;
          return target.collectionGroup(collectionId);
        };
      }
      const value = Reflect.get(target, prop, receiver);
      return typeof value === "function" ? value.bind(target) : value;
    },
  });
  return { db: wrapped, queries: () => queries };
}

beforeEach(async () => {
  await clearFirestore();
});

describe("dedupeDeviceToken", () => {
  test("deletes the same token under another user and keeps this doc", async () => {
    const path = devicePath(ALICE, "phone");
    await db.doc(path).set(deviceDoc(TOKEN));
    await db.doc(devicePath(BOB, "phone")).set(deviceDoc(TOKEN));
    await db.doc(devicePath(BOB, "tablet")).set(deviceDoc(OTHER));
    const spy = countingDb(db);

    await dedupeDeviceToken(spy.db, path, null, TOKEN);

    expect(spy.queries()).toBe(1);
    expect((await db.doc(path).get()).exists).toBe(true);
    expect((await db.doc(devicePath(BOB, "phone")).get()).exists).toBe(false);
    expect((await db.doc(devicePath(BOB, "tablet")).get()).exists).toBe(true);
  });

  test("deletes the same token under this user's other device and keeps this doc", async () => {
    const path = devicePath(ALICE, "phone-new");
    await db.doc(path).set(deviceDoc(TOKEN));
    await db.doc(devicePath(ALICE, "phone-old")).set(deviceDoc(TOKEN));
    const spy = countingDb(db);

    await dedupeDeviceToken(spy.db, path, null, TOKEN);

    expect(spy.queries()).toBe(1);
    expect((await db.doc(path).get()).exists).toBe(true);
    expect((await db.doc(devicePath(ALICE, "phone-old")).get()).exists).toBe(false);
  });

  test("an unchanged token does no query", async () => {
    const path = devicePath(ALICE, "phone");
    await db.doc(path).set(deviceDoc(TOKEN));
    await db.doc(devicePath(BOB, "phone")).set(deviceDoc(TOKEN));
    const spy = countingDb(db);

    await dedupeDeviceToken(spy.db, path, TOKEN, TOKEN);

    expect(spy.queries()).toBe(0);
    expect((await db.doc(path).get()).exists).toBe(true);
    expect((await db.doc(devicePath(BOB, "phone")).get()).exists).toBe(true);
  });

  test("a delete does no query", async () => {
    await db.doc(devicePath(BOB, "phone")).set(deviceDoc(TOKEN));
    const spy = countingDb(db);

    await dedupeDeviceToken(spy.db, devicePath(ALICE, "phone"), TOKEN, null);

    expect(spy.queries()).toBe(0);
    expect((await db.doc(devicePath(BOB, "phone")).get()).exists).toBe(true);
  });

  test("no match is a no-op", async () => {
    const path = devicePath(ALICE, "phone");
    await db.doc(path).set(deviceDoc(TOKEN));
    await db.doc(devicePath(BOB, "tablet")).set(deviceDoc(OTHER));
    const spy = countingDb(db);

    await dedupeDeviceToken(spy.db, path, null, TOKEN);

    expect(spy.queries()).toBe(1);
    expect((await db.doc(path).get()).exists).toBe(true);
    expect((await db.doc(devicePath(BOB, "tablet")).get()).exists).toBe(true);
  });
});
