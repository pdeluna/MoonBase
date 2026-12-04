import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { TokenVerifier } from "livekit-server-sdk";
import {
  CallError,
  RECONCILE_GRACE_MS,
  TOKEN_TTL_SECONDS,
  joinCall,
  type JoinCallDeps,
  type JoinCallResult,
} from "../../src/calls/joinCall";
import { buildRoomName } from "../../src/calls/roomName";
import type { RoomGateway } from "../../src/calls/roomGateway";
import {
  API_KEY,
  API_SECRET,
  LIVEKIT_URL,
  FakeRooms,
  clearFirestore,
  emulatorDb,
  startTogether,
} from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CAROL = "carol";
const BASE = "base1";

const db = emulatorDb();

async function seedBase(memberUids: string[]): Promise<void> {
  await db.doc(`bases/${BASE}`).set({
    name: "Family",
    ownerUid: memberUids[0],
    memberUids,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  });
}

async function seedLiveCall(createdAtMs: number, callId: string): Promise<string> {
  const roomName = buildRoomName("base", BASE, callId);
  await db.doc(`bases/${BASE}/calls/${callId}`).set({
    schemaVersion: 1,
    status: "live",
    roomName,
    createdBy: ALICE,
    createdAt: Timestamp.fromMillis(createdAtMs),
    endedAt: null,
    endedReason: null,
  });
  return roomName;
}

function deps(options: {
  rooms: RoomGateway;
  uid: string | null;
  input: unknown;
  now?: Date;
  beforeTransaction?: () => Promise<void>;
  db?: Firestore;
}): JoinCallDeps {
  return {
    db: options.db ?? db,
    rooms: options.rooms,
    tokens: {
      apiKey: API_KEY,
      apiSecret: API_SECRET,
      url: LIVEKIT_URL,
      ttlSeconds: TOKEN_TTL_SECONDS,
    },
    uid: options.uid,
    input: options.input,
    now: options.now,
    beforeTransaction: options.beforeTransaction,
  };
}

async function catchError(run: () => Promise<unknown>): Promise<CallError> {
  try {
    await run();
  } catch (err) {
    expect(err).toBeInstanceOf(CallError);
    return err as CallError;
  }
  throw new Error("expected CallError");
}

async function expectToken(
  result: JoinCallResult,
  uid: string,
  roomName: string,
  name: string,
): Promise<void> {
  const claims = await new TokenVerifier(API_KEY, API_SECRET).verify(result.token);
  expect(claims.sub).toBe(uid);
  expect(claims.name).toBe(name);
  expect(claims.video).toMatchObject({
    roomJoin: true,
    room: roomName,
    canPublish: true,
    canPublishSources: ["microphone", "camera"],
    canSubscribe: true,
    canPublishData: false,
  });
  expect(claims.exp).toEqual(expect.any(Number));
  expect(claims.nbf).toEqual(expect.any(Number));
  expect((claims.exp ?? 0) - (claims.nbf ?? 0)).toBe(TOKEN_TTL_SECONDS);
}

beforeEach(async () => {
  await clearFirestore();
});

describe("joinCall", () => {
  test("unauthenticated, bad input, and an unsupported scope are rejected", async () => {
    await seedBase([ALICE]);
    const rooms = new FakeRooms();
    const unauthenticated = await catchError(() =>
      joinCall(deps({
        rooms,
        uid: null,
        input: { scope: { type: "base", id: BASE } },
      })),
    );
    const badInput = await catchError(() =>
      joinCall(deps({
        rooms,
        uid: ALICE,
        input: { scope: { type: "base", id: "" } },
      })),
    );
    const unsupported = await catchError(() =>
      joinCall(deps({
        rooms,
        uid: ALICE,
        input: { scope: { type: "conversation", id: "conv1" } },
      })),
    );
    expect(unauthenticated).toMatchObject({
      code: "unauthenticated",
      message: "unauthenticated",
    });
    expect(badInput).toMatchObject({
      code: "invalid-argument",
      message: "invalid-argument",
    });
    expect(unsupported).toMatchObject({
      code: "invalid-argument",
      message: "invalid-argument",
    });
    expect(rooms.createCalls).toEqual([]);
  });

  test("a missing base and a non-member get the same permission-denied error", async () => {
    const rooms = new FakeRooms();
    const missing = await catchError(() =>
      joinCall(deps({
        rooms,
        uid: ALICE,
        input: { scope: { type: "base", id: BASE } },
      })),
    );
    await seedBase([ALICE]);
    const stranger = await catchError(() =>
      joinCall(deps({
        rooms,
        uid: CAROL,
        input: { scope: { type: "base", id: BASE } },
      })),
    );
    expect(missing.code).toBe("permission-denied");
    expect(missing.message).toBe("permission-denied");
    expect(stranger.code).toBe(missing.code);
    expect(stranger.message).toBe(missing.message);
    expect(rooms.createCalls).toEqual([]);
    const calls = await db.collection(`bases/${BASE}/calls`).get();
    expect(calls.size).toBe(0);
  });

  test("the first join creates one live doc, the lock, the room, and a 15-minute token", async () => {
    await seedBase([ALICE, BOB]);
    await db.doc(`users/${ALICE}`).set({
      nickname: "Ada",
      themeMode: "light",
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      schemaVersion: 1,
    });
    const rooms = new FakeRooms();
    const result = await joinCall(deps({
      rooms,
      uid: ALICE,
      input: { scope: { type: "base", id: BASE } },
    }));

    const call = await db.doc(`bases/${BASE}/calls/${result.callId}`).get();
    const roomName = `base:${BASE}:${result.callId}`;
    expect(call.data()).toMatchObject({
      schemaVersion: 1,
      status: "live",
      roomName,
      createdBy: ALICE,
      endedAt: null,
      endedReason: null,
    });
    expect(call.get("createdAt")).toBeInstanceOf(Timestamp);
    expect(call.get("participants")).toBeUndefined();
    expect(result.url).toBe(LIVEKIT_URL);
    await expectToken(result, ALICE, roomName, "Ada");

    const lock = await db.doc(`bases/${BASE}/locks/call`).get();
    expect(lock.data()).toMatchObject({ schemaVersion: 1 });
    expect(lock.get("touchedAt")).toBeInstanceOf(Timestamp);
    expect(rooms.existsChecks).toEqual([]);
    expect(rooms.createCalls).toEqual([roomName]);
  });

  test("a second join returns the same callId and an empty name when the profile is missing", async () => {
    await seedBase([ALICE, BOB]);
    const rooms = new FakeRooms();
    const first = await joinCall(deps({
      rooms,
      uid: ALICE,
      input: { scope: { type: "base", id: BASE } },
    }));
    const second = await joinCall(deps({
      rooms,
      uid: BOB,
      input: { scope: { type: "base", id: BASE } },
    }));

    expect(second.callId).toBe(first.callId);
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
    await expectToken(second, BOB, `base:${BASE}:${first.callId}`, "");
    expect(rooms.createCalls).toEqual([
      `base:${BASE}:${first.callId}`,
      `base:${BASE}:${first.callId}`,
    ]);
  });

  test("two parallel joins with no lock doc create one live call", async () => {
    await seedBase([ALICE, BOB]);
    const rooms = new FakeRooms();
    const beforeTransaction = startTogether(2);
    const [alice, bob] = await Promise.all([
      joinCall(deps({
        rooms,
        uid: ALICE,
        input: { scope: { type: "base", id: BASE } },
        beforeTransaction,
      })),
      joinCall(deps({
        rooms,
        uid: BOB,
        input: { scope: { type: "base", id: BASE } },
        beforeTransaction,
      })),
    ]);

    expect(alice.callId).toBe(bob.callId);
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
    expect(live.docs[0].id).toBe(alice.callId);
    const lock = await db.doc(`bases/${BASE}/locks/call`).get();
    expect(lock.exists).toBe(true);
  });

  test("two parallel joins with the lock doc already present create one live call", async () => {
    await seedBase([ALICE, BOB]);
    await db.doc(`bases/${BASE}/locks/call`).set({
      schemaVersion: 1,
      touchedAt: Timestamp.fromMillis(1_700_000_000_000),
    });
    const rooms = new FakeRooms();
    const beforeTransaction = startTogether(2);
    const [alice, bob] = await Promise.all([
      joinCall(deps({
        rooms,
        uid: ALICE,
        input: { scope: { type: "base", id: BASE } },
        beforeTransaction,
      })),
      joinCall(deps({
        rooms,
        uid: BOB,
        input: { scope: { type: "base", id: BASE } },
        beforeTransaction,
      })),
    ]);

    expect(alice.callId).toBe(bob.callId);
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
    expect(live.docs[0].id).toBe(alice.callId);
  });

  test("a just-created live call is reused when its room does not exist yet", async () => {
    await seedBase([ALICE, BOB]);
    const now = new Date();
    const roomName = await seedLiveCall(now.getTime() - 30_000, "call-young");
    const rooms = new FakeRooms();
    const result = await joinCall(deps({
      rooms,
      uid: BOB,
      input: { scope: { type: "base", id: BASE } },
      now,
    }));

    expect(result.callId).toBe("call-young");
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
    expect(live.docs[0].get("endedReason")).toBeNull();
    expect(live.docs[0].get("status")).toBe("live");
    expect(rooms.existsChecks).toEqual([]);
    expect(rooms.createCalls).toEqual([roomName]);
  });

  test("a stale live call whose room is gone is reconciled and a new call starts", async () => {
    await seedBase([ALICE]);
    const now = new Date();
    const oldRoom = await seedLiveCall(now.getTime() - RECONCILE_GRACE_MS - 1_000, "call-stale");
    const rooms = new FakeRooms();
    const result = await joinCall(deps({
      rooms,
      uid: ALICE,
      input: { scope: { type: "base", id: BASE } },
      now,
    }));

    expect(result.callId).not.toBe("call-stale");
    const oldCall = await db.doc(`bases/${BASE}/calls/call-stale`).get();
    expect(oldCall.data()).toMatchObject({
      status: "ended",
      endedReason: "reconciled",
    });
    expect(oldCall.get("endedAt")).toBeInstanceOf(Timestamp);
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
    expect(live.docs[0].id).toBe(result.callId);
    expect(rooms.existsChecks).toEqual([oldRoom]);
    await expectToken(result, ALICE, `base:${BASE}:${result.callId}`, "");
  });

  test("a call already ended with room_finished keeps that reason after a reconcile attempt", async () => {
    await seedBase([ALICE]);
    const now = new Date();
    const endedAt = Timestamp.fromMillis(now.getTime() - 500);
    const roomName = await seedLiveCall(
      now.getTime() - RECONCILE_GRACE_MS - 1_000,
      "call-finished",
    );
    const rooms: RoomGateway = {
      async roomExists(name) {
        expect(name).toBe(roomName);
        await db.doc(`bases/${BASE}/calls/call-finished`).update({
          status: "ended",
          endedAt,
          endedReason: "room_finished",
        });
        return false;
      },
      async createRoom() {},
      async listParticipantIdentities() {
        return [];
      },
    };
    const result = await joinCall(deps({
      rooms,
      uid: ALICE,
      input: { scope: { type: "base", id: BASE } },
      now,
    }));

    expect(result.callId).not.toBe("call-finished");
    const finished = await db.doc(`bases/${BASE}/calls/call-finished`).get();
    expect(finished.data()).toMatchObject({
      status: "ended",
      endedReason: "room_finished",
    });
    expect(finished.get("endedAt").toMillis()).toBe(endedAt.toMillis());
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
    expect(live.docs[0].id).toBe(result.callId);
  });

  test("a stale live call whose room still exists is reused", async () => {
    await seedBase([ALICE]);
    const now = new Date();
    const roomName = await seedLiveCall(now.getTime() - RECONCILE_GRACE_MS - 1_000, "call-open");
    const rooms = new FakeRooms([roomName]);
    const result = await joinCall(deps({
      rooms,
      uid: ALICE,
      input: { scope: { type: "base", id: BASE } },
      now,
    }));

    expect(result.callId).toBe("call-open");
    const call = await db.doc(`bases/${BASE}/calls/call-open`).get();
    expect(call.get("status")).toBe("live");
    expect(call.get("endedReason")).toBeNull();
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
  });

  test("callId joins that call and does not take the lock", async () => {
    await seedBase([ALICE]);
    const roomName = await seedLiveCall(Date.now(), "call-exact");
    const touchedAt = Timestamp.fromMillis(1_700_000_000_000);
    await db.doc(`bases/${BASE}/locks/call`).set({
      schemaVersion: 1,
      touchedAt,
    });
    const rooms = new FakeRooms();
    const result = await joinCall(deps({
      rooms,
      uid: ALICE,
      input: { scope: { type: "base", id: BASE }, callId: "call-exact" },
    }));

    expect(result.callId).toBe("call-exact");
    await expectToken(result, ALICE, roomName, "");
    expect(rooms.existsChecks).toEqual([]);
    expect(rooms.createCalls).toEqual([roomName]);
    const lock = await db.doc(`bases/${BASE}/locks/call`).get();
    expect(lock.get("touchedAt").toMillis()).toBe(touchedAt.toMillis());
    const live = await db.collection(`bases/${BASE}/calls`).where("status", "==", "live").get();
    expect(live.size).toBe(1);
  });

  test("callId of an ended or missing call is call-ended", async () => {
    await seedBase([ALICE]);
    await db.doc(`bases/${BASE}/calls/call-ended`).set({
      schemaVersion: 1,
      status: "ended",
      roomName: buildRoomName("base", BASE, "call-ended"),
      createdBy: ALICE,
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      endedAt: Timestamp.fromMillis(1_700_000_100_000),
      endedReason: "room_finished",
    });
    const rooms = new FakeRooms();
    const ended = await catchError(() =>
      joinCall(deps({
        rooms,
        uid: ALICE,
        input: { scope: { type: "base", id: BASE }, callId: "call-ended" },
      })),
    );
    const missing = await catchError(() =>
      joinCall(deps({
        rooms,
        uid: ALICE,
        input: { scope: { type: "base", id: BASE }, callId: "call-missing" },
      })),
    );
    expect(ended).toMatchObject({ code: "failed-precondition", message: "call-ended" });
    expect(missing).toMatchObject({ code: "failed-precondition", message: "call-ended" });
    expect(rooms.createCalls).toEqual([]);
    const lock = await db.doc(`bases/${BASE}/locks/call`).get();
    expect(lock.exists).toBe(false);
  });

  test("joining accepts a ringing ring", async () => {
    await seedBase([ALICE]);
    const roomName = await seedLiveCall(Date.now(), "call-ring");
    await db.doc(`bases/${BASE}/calls/call-ring/rings/${ALICE}`).set({
      ringerUid: BOB,
      status: "ringing",
      ringCount: 2,
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      expiresAt: Timestamp.fromMillis(1_700_000_030_000),
      updatedAt: Timestamp.fromMillis(1_700_000_000_000),
      schemaVersion: 1,
    });

    const result = await joinCall(deps({
      rooms: new FakeRooms(),
      uid: ALICE,
      input: { scope: { type: "base", id: BASE }, callId: "call-ring" },
    }));

    expect(result.callId).toBe("call-ring");
    await expectToken(result, ALICE, roomName, "");
    const ring = await db.doc(`bases/${BASE}/calls/call-ring/rings/${ALICE}`).get();
    expect(ring.get("status")).toBe("accepted");
    expect(ring.get("endedReason")).toBe("answered");
    expect(ring.get("ringCount")).toBe(2);
    expect(ring.get("ringerUid")).toBe(BOB);
    expect(ring.get("schemaVersion")).toBe(1);
  });

  test("joining with no ring doc does not write one", async () => {
    await seedBase([ALICE]);
    const roomName = await seedLiveCall(Date.now(), "call-none");

    const result = await joinCall(deps({
      rooms: new FakeRooms(),
      uid: ALICE,
      input: { scope: { type: "base", id: BASE }, callId: "call-none" },
    }));

    expect(result.callId).toBe("call-none");
    await expectToken(result, ALICE, roomName, "");
    expect((await db.doc(`bases/${BASE}/calls/call-none/rings/${ALICE}`).get()).exists).toBe(false);
  });

  test("a failing ring accept still returns the join", async () => {
    await seedBase([ALICE]);
    const roomName = await seedLiveCall(Date.now(), "call-fail");
    const ringRef = db.doc(`bases/${BASE}/calls/call-fail/rings/${ALICE}`);
    await ringRef.set({
      ringerUid: BOB,
      status: "ringing",
      ringCount: 1,
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      expiresAt: Timestamp.fromMillis(1_700_000_030_000),
      updatedAt: Timestamp.fromMillis(1_700_000_000_000),
      schemaVersion: 1,
    });
    const errorSpy = jest.spyOn(logger, "error").mockImplementation(() => undefined);
    try {
      const result = await joinCall(deps({
        db: dbWithFailingTransaction(db),
        rooms: new FakeRooms(),
        uid: ALICE,
        input: { scope: { type: "base", id: BASE }, callId: "call-fail" },
      }));

      expect(result.callId).toBe("call-fail");
      await expectToken(result, ALICE, roomName, "");
      expect(errorSpy).toHaveBeenCalledWith("joinCall ring accept failed");
      expect((await ringRef.get()).get("status")).toBe("ringing");
    } finally {
      errorSpy.mockRestore();
    }
  });
});

function dbWithFailingTransaction(real: Firestore): Firestore {
  return new Proxy(real, {
    get(target, prop, receiver) {
      if (prop === "runTransaction") {
        return () => Promise.reject(new Error("ring write failed"));
      }
      const value = Reflect.get(target, prop, receiver);
      return typeof value === "function" ? value.bind(target) : value;
    },
  }) as Firestore;
}
