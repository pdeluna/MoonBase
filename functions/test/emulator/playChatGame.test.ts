import { randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { Timestamp } from "firebase-admin/firestore";
import { playChatGame } from "../../src/chatGames/playChatGame";
import type { Rng } from "../../src/chatGames/roll";
import { clearFirestore, emulatorDb } from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CAROL = "carol";
const BASE = "base1";

const db = emulatorDb();

const cases = JSON.parse(
  readFileSync(resolve(__dirname, "../../../fixtures/chat_game_cases.json"), "utf8"),
) as { valid: { name: string; request: unknown }[]; invalid: { name: string; request: unknown }[] };

function scripted(values: number[]): Rng {
  let i = 0;
  return (max) => {
    const v = values[i++];
    if (v === undefined || v < 0 || v >= max) {
      throw new Error(`scripted ${v} out of range for ${max}`);
    }
    return v;
  };
}

async function seedBase(memberUids: string[]): Promise<void> {
  await db.doc(`bases/${BASE}`).set({
    name: "Family",
    ownerUid: memberUids[0],
    memberUids,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  });
}

function input(requestId: string, request: unknown, baseId = BASE) {
  return { baseId, requestId, request };
}

beforeEach(async () => {
  await clearFirestore();
  await seedBase([ALICE, BOB]);
});

test("rejects a signed-out caller", async () => {
  await expect(
    playChatGame({ db, uid: null, input: input(randomUUID(), { kind: "coin" }) }),
  ).rejects.toMatchObject({ code: "unauthenticated" });
});

test("rejects a non-member and writes nothing", async () => {
  const requestId = randomUUID();
  await expect(
    playChatGame({ db, uid: CAROL, input: input(requestId, { kind: "coin" }) }),
  ).rejects.toMatchObject({ code: "permission-denied" });
  expect((await db.doc(`bases/${BASE}/messages/${requestId}`).get()).exists).toBe(false);
});

test("rejects a missing base as permission-denied", async () => {
  await expect(
    playChatGame({ db, uid: ALICE, input: input(randomUUID(), { kind: "coin" }, "nobase") }),
  ).rejects.toMatchObject({ code: "permission-denied" });
});

test("rejects a request id that is not a UUID v4", async () => {
  await expect(
    playChatGame({ db, uid: ALICE, input: input("not-a-uuid", { kind: "coin" }) }),
  ).rejects.toMatchObject({ code: "invalid-argument" });
});

test.each(cases.invalid.map((c) => [c.name, c.request]))(
  "rejects invalid case: %s",
  async (_name, request) => {
    await expect(
      playChatGame({ db, uid: ALICE, input: input(randomUUID(), request) }),
    ).rejects.toMatchObject({ code: "invalid-argument" });
  },
);

test.each(cases.valid.map((c) => [c.name, c.request]))(
  "plays valid case: %s",
  async (_name, request) => {
    const requestId = randomUUID();
    const result = await playChatGame({ db, uid: ALICE, input: input(requestId, request) });
    expect(result).toEqual({ messageId: requestId });
    const snap = await db.doc(`bases/${BASE}/messages/${requestId}`).get();
    expect(snap.get("game.source")).toBe("server");
  },
);

test("writes the full message shape", async () => {
  const requestId = randomUUID();
  await playChatGame({
    db,
    uid: ALICE,
    input: input(requestId, { kind: "dice", count: 2, sides: 6 }),
    rng: scripted([2, 4]),
  });
  const data = (await db.doc(`bases/${BASE}/messages/${requestId}`).get()).data();
  expect(data).toMatchObject({
    authorUid: ALICE,
    text: "🎲 Rolled 2d6: 3 + 5 = 8",
    schemaVersion: 1,
    mediaPaths: [],
    game: {
      kind: "dice",
      source: "server",
      input: { count: 2, sides: 6 },
      result: { rolls: [3, 5], total: 8 },
    },
  });
  expect(data?.createdAt).toBeInstanceOf(Timestamp);
  expect(Object.keys(data ?? {}).sort()).toEqual(
    ["authorUid", "createdAt", "game", "mediaPaths", "schemaVersion", "text"],
  );
});

test("stores a trimmed prompt and puts it in the text", async () => {
  const requestId = randomUUID();
  await playChatGame({
    db,
    uid: ALICE,
    input: input(requestId, { kind: "coin", prompt: "  Dishes? " }),
    rng: scripted([0]),
  });
  const snap = await db.doc(`bases/${BASE}/messages/${requestId}`).get();
  expect(snap.get("game.prompt")).toBe("Dishes?");
  expect(snap.get("text")).toBe("Dishes? — 🪙 Flipped a coin: Heads");
});

test("a retry with the same request id returns the first result and never rolls again", async () => {
  const requestId = randomUUID();
  const request = { kind: "dice", count: 2, sides: 6 };
  await playChatGame({ db, uid: ALICE, input: input(requestId, request), rng: scripted([2, 4]) });
  const retry = await playChatGame({
    db,
    uid: ALICE,
    input: input(requestId, request),
    rng: () => {
      throw new Error("must not roll on retry");
    },
  });
  expect(retry).toEqual({ messageId: requestId });
  const snap = await db.doc(`bases/${BASE}/messages/${requestId}`).get();
  expect(snap.get("game.result.rolls")).toEqual([3, 5]);
});

test("a request id already used by someone else's message is refused", async () => {
  const requestId = randomUUID();
  await db.doc(`bases/${BASE}/messages/${requestId}`).set({
    authorUid: BOB,
    text: "hi",
    createdAt: Timestamp.fromMillis(1_700_000_000_200),
    schemaVersion: 1,
    mediaPaths: [],
  });
  await expect(
    playChatGame({ db, uid: ALICE, input: input(requestId, { kind: "coin" }) }),
  ).rejects.toMatchObject({ code: "already-exists" });
});
