import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { cleanupDeletedBaseData } from "../../src/bases/cleanupDeletedBase";
import { clearFirestore, PROJECT_ID } from "../emulator/helpers";

const BUCKET = `${PROJECT_ID}.appspot.com`;
const ABC_PHOTO = "bases/abc/media/11111111-1111-1111-1111-111111111111.jpg";
const ABC_POSTER = "bases/abc/media/11111111-1111-1111-1111-111111111111.poster.jpg";
const ABCD_PHOTO = "bases/abcd/media/22222222-2222-2222-2222-222222222222.jpg";

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error("FIRESTORE_EMULATOR_HOST is not set. Run via npm run test:emulator:storage.");
}
if (!process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
  throw new Error(
    "FIREBASE_STORAGE_EMULATOR_HOST is not set. Run via npm run test:emulator:storage.",
  );
}

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID, storageBucket: BUCKET });
}

const db = getFirestore();
const bucket = getStorage().bucket();

async function seedBase(baseId: string): Promise<void> {
  const base = db.doc(`bases/${baseId}`);
  await base.set({ name: baseId, schemaVersion: 1 });
  await base.collection("messages").doc("m1").set({ text: "hi", schemaVersion: 1 });
  await base.collection("locations").doc("u1").set({ schemaVersion: 1 });
  await base.collection("locationRequests").doc("u1").set({ schemaVersion: 1 });
  await base.collection("memberSettings").doc("u1").set({ schemaVersion: 1 });
  await base.collection("reactions").doc("r1").set({ schemaVersion: 1 });
  await base.collection("locks").doc("l1").set({ schemaVersion: 1 });
  const call = base.collection("calls").doc("c1");
  await call.set({ schemaVersion: 1 });
  await call.collection("private").doc("p1").set({ schemaVersion: 1 });
  await call.collection("rings").doc("u1").set({ schemaVersion: 1 });
  await db.collection("inviteCodes").doc(`${baseId}-code`).set({
    baseId,
    schemaVersion: 1,
  });
}

async function exists(path: string): Promise<boolean> {
  const snap = await db.doc(path).get();
  return snap.exists;
}

describe("cleanupDeletedBase", () => {
  beforeEach(async () => {
    await clearFirestore();
    await bucket.deleteFiles({ prefix: "bases/" });
  });

  test("removes leftovers for abc and leaves abcd in place", async () => {
    await seedBase("abc");
    await seedBase("abcd");
    await bucket.file(ABC_PHOTO).save("abc-photo");
    await bucket.file(ABC_POSTER).save("abc-poster");
    await bucket.file(ABCD_PHOTO).save("abcd-photo");
    // The trigger runs after the base document itself is gone.
    await db.doc("bases/abc").delete();

    await cleanupDeletedBaseData({ db, bucket, baseId: "abc" });

    expect(await exists("bases/abc/messages/m1")).toBe(false);
    expect(await exists("bases/abc/locations/u1")).toBe(false);
    expect(await exists("bases/abc/locationRequests/u1")).toBe(false);
    expect(await exists("bases/abc/memberSettings/u1")).toBe(false);
    expect(await exists("bases/abc/reactions/r1")).toBe(false);
    expect(await exists("bases/abc/locks/l1")).toBe(false);
    expect(await exists("bases/abc/calls/c1")).toBe(false);
    expect(await exists("bases/abc/calls/c1/private/p1")).toBe(false);
    expect(await exists("bases/abc/calls/c1/rings/u1")).toBe(false);
    expect(await exists("inviteCodes/abc-code")).toBe(false);
    expect((await bucket.file(ABC_PHOTO).exists())[0]).toBe(false);
    expect((await bucket.file(ABC_POSTER).exists())[0]).toBe(false);

    expect(await exists("bases/abcd")).toBe(true);
    expect(await exists("bases/abcd/messages/m1")).toBe(true);
    expect(await exists("inviteCodes/abcd-code")).toBe(true);
    expect((await bucket.file(ABCD_PHOTO).exists())[0]).toBe(true);

    await expect(
      cleanupDeletedBaseData({ db, bucket, baseId: "abc" }),
    ).resolves.toBeUndefined();

    expect(await exists("bases/abcd/messages/m1")).toBe(true);
    expect(await exists("inviteCodes/abcd-code")).toBe(true);
    expect((await bucket.file(ABCD_PHOTO).exists())[0]).toBe(true);
  });
});
