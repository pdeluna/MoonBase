import { Timestamp } from "firebase-admin/firestore";
import { CHAT_MUTE_FOREVER } from "../../src/notifications/notifyChatMessage";
import { setChatMute } from "../../src/notifications/setChatMute";
import { clearFirestore, emulatorDb } from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CAROL = "carol";
const BASE = "base1";
const NOW_MS = 1_700_000_000_000;

const db = emulatorDb();
const now = Timestamp.fromMillis(NOW_MS);

async function seedBase(memberUids: string[]): Promise<void> {
  await db.doc(`bases/${BASE}`).set({
    name: "Family",
    ownerUid: memberUids[0],
    memberUids,
    createdAt: Timestamp.fromMillis(NOW_MS),
    schemaVersion: 1,
  });
}

beforeEach(async () => {
  await clearFirestore();
  await seedBase([ALICE, BOB]);
});

test("rejects a signed-out caller", async () => {
  await expect(
    setChatMute({ db, uid: null, input: { baseId: BASE, choice: 1 }, now }),
  ).rejects.toMatchObject({ code: "unauthenticated" });
});

test("rejects a non-member and writes nothing", async () => {
  await expect(
    setChatMute({
      db,
      uid: CAROL,
      input: { baseId: BASE, choice: 1 },
      now,
    }),
  ).rejects.toMatchObject({ code: "permission-denied" });
  expect(
    (await db.doc(`bases/${BASE}/memberSettings/${CAROL}`).get()).exists,
  ).toBe(false);
});

test("rejects invalid input", async () => {
  await expect(
    setChatMute({
      db,
      uid: BOB,
      input: { baseId: BASE, choice: 3 },
      now,
    }),
  ).rejects.toMatchObject({ code: "invalid-argument" });
});

test.each([
  [1, NOW_MS + 1 * 60 * 60 * 1000],
  [2, NOW_MS + 2 * 60 * 60 * 1000],
  [4, NOW_MS + 4 * 60 * 60 * 1000],
  [8, NOW_MS + 8 * 60 * 60 * 1000],
] as const)("mute for %s hour(s)", async (choice, untilMs) => {
  const result = await setChatMute({
    db,
    uid: BOB,
    input: { baseId: BASE, choice },
    now,
  });
  expect(result.chatMutedUntilMs).toBe(untilMs);
  const snap = await db.doc(`bases/${BASE}/memberSettings/${BOB}`).get();
  expect(snap.get("chatMutedUntil").toMillis()).toBe(untilMs);
  expect(snap.get("updatedBy")).toBe(BOB);
  expect(snap.get("schemaVersion")).toBe(1);
  expect(snap.get("callStartedMuted")).toBeUndefined();
});

test("forever mute uses CHAT_MUTE_FOREVER", async () => {
  const result = await setChatMute({
    db,
    uid: BOB,
    input: { baseId: BASE, choice: "forever" },
    now,
  });
  expect(result.chatMutedUntilMs).toBe(CHAT_MUTE_FOREVER.getTime());
  const snap = await db.doc(`bases/${BASE}/memberSettings/${BOB}`).get();
  expect(snap.get("chatMutedUntil").toDate()).toEqual(CHAT_MUTE_FOREVER);
});

test("off deletes chatMutedUntil and leaves callStartedMuted", async () => {
  await db.doc(`bases/${BASE}/memberSettings/${BOB}`).set({
    callStartedMuted: true,
    chatMutedUntil: Timestamp.fromMillis(NOW_MS + 60 * 60 * 1000),
    updatedBy: BOB,
    updatedAt: Timestamp.fromMillis(NOW_MS),
    schemaVersion: 1,
  });

  const result = await setChatMute({
    db,
    uid: BOB,
    input: { baseId: BASE, choice: "off" },
    now,
  });
  expect(result.chatMutedUntilMs).toBeNull();
  const snap = await db.doc(`bases/${BASE}/memberSettings/${BOB}`).get();
  expect(snap.get("chatMutedUntil")).toBeUndefined();
  expect(snap.get("callStartedMuted")).toBe(true);
});
