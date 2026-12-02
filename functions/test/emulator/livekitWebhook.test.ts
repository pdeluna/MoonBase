import { Timestamp, type DocumentSnapshot } from "firebase-admin/firestore";
import { handleLivekitWebhook } from "../../src/calls/livekitWebhook";
import type { RoomGateway } from "../../src/calls/roomGateway";
import { buildRoomName } from "../../src/calls/roomName";
import {
  API_KEY,
  API_SECRET,
  FakeRooms,
  clearFirestore,
  emulatorDb,
  signBody,
} from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CARA = "cara";
const BASE = "base1";
const CALL = "call1";

const db = emulatorDb();

async function seedLiveCall(): Promise<string> {
  const roomName = buildRoomName("base", BASE, CALL);
  await db.doc(`bases/${BASE}/calls/${CALL}`).set({
    schemaVersion: 1,
    status: "live",
    roomName,
    createdBy: ALICE,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    endedAt: null,
    endedReason: null,
  });
  return roomName;
}

function ringDoc(status: string) {
  return {
    ringerUid: ALICE,
    status,
    ringCount: 1,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    expiresAt: Timestamp.fromMillis(1_700_000_030_000),
    updatedAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  };
}

function eventBody(event: string, roomName: string): string {
  return JSON.stringify({
    event,
    room: {
      sid: "RM_test",
      name: roomName,
      emptyTimeout: 60,
      departureTimeout: 60,
      maxParticipants: 8,
    },
    id: "EV_test",
    createdAt: "1700000000",
  });
}

async function post(
  body: string,
  rooms: RoomGateway,
  authorization?: string,
  method = "POST",
) {
  return handleLivekitWebhook({
    db,
    rooms,
    apiKey: API_KEY,
    apiSecret: API_SECRET,
    method,
    rawBody: body,
    authorization,
  });
}

function expectSameWrite(before: DocumentSnapshot, after: DocumentSnapshot): void {
  expect(after.data()).toEqual(before.data());
  const beforeTime = before.updateTime;
  const afterTime = after.updateTime;
  if (!beforeTime || !afterTime) {
    throw new Error("expected both snapshots to have updateTime");
  }
  expect(afterTime.isEqual(beforeTime)).toBe(true);
}

beforeEach(async () => {
  await clearFirestore();
});

describe("livekitWebhook", () => {
  test("room_finished while the room is gone ends the live call", async () => {
    const roomName = await seedLiveCall();
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", roomName);
    const result = await post(body, rooms, await signBody(body));

    expect(result.status).toBe(200);
    expect(rooms.existsChecks).toEqual([roomName]);
    const call = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    expect(call.data()).toMatchObject({
      status: "ended",
      endedReason: "room_finished",
    });
    expect(call.get("endedAt")).toBeInstanceOf(Timestamp);
  });

  test("room_finished while the room exists again does not write", async () => {
    const roomName = await seedLiveCall();
    const ringRef = db.doc(`bases/${BASE}/calls/${CALL}/rings/bob`);
    await ringRef.set(ringDoc("ringing"));
    const before = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    const ringBefore = await ringRef.get();
    const rooms = new FakeRooms([roomName]);
    const body = eventBody("room_finished", roomName);
    const result = await post(body, rooms, await signBody(body));
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(result.status).toBe(200);
    expect(rooms.existsChecks).toEqual([roomName]);
    expect(after.get("status")).toBe("live");
    expectSameWrite(before, after);
    expectSameWrite(ringBefore, await ringRef.get());
  });

  test("a repeated room_finished changes nothing", async () => {
    const roomName = await seedLiveCall();
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", roomName);
    const authorization = await signBody(body);
    await post(body, rooms, authorization);
    const ended = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    const again = await post(body, rooms, authorization);
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(again.status).toBe(200);
    expectSameWrite(ended, after);
  });

  test("room_finished does not overwrite an already ended call", async () => {
    const roomName = buildRoomName("base", BASE, CALL);
    await db.doc(`bases/${BASE}/calls/${CALL}`).set({
      schemaVersion: 1,
      status: "ended",
      roomName,
      createdBy: ALICE,
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      endedAt: Timestamp.fromMillis(1_700_000_100_000),
      endedReason: "reconciled",
    });
    const before = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", roomName);
    const result = await post(body, rooms, await signBody(body));
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(result.status).toBe(200);
    expect(after.data()).toEqual(before.data());
    expect(after.get("endedReason")).toBe("reconciled");
  });

  test("an unknown room name returns 200 and does not write", async () => {
    await seedLiveCall();
    const before = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", "conversation:conv1:call9");
    const result = await post(body, rooms, await signBody(body));
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(result.status).toBe(200);
    expect(rooms.existsChecks).toEqual([]);
    expectSameWrite(before, after);
    const calls = await db.collection(`bases/${BASE}/calls`).get();
    expect(calls.size).toBe(1);
  });

  test("other events are ignored", async () => {
    const roomName = await seedLiveCall();
    const before = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    const rooms = new FakeRooms();
    const body = eventBody("participant_joined", roomName);
    const result = await post(body, rooms, await signBody(body));
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(result.status).toBe(200);
    expect(rooms.existsChecks).toEqual([]);
    expect(after.get("status")).toBe("live");
    expectSameWrite(before, after);
  });

  test("a bad signature returns 401 and does not write", async () => {
    await seedLiveCall();
    const before = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", buildRoomName("base", BASE, CALL));
    const result = await post(body, rooms, "not-a-signature");
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(result.status).toBe(401);
    expect(rooms.existsChecks).toEqual([]);
    expectSameWrite(before, after);
  });

  test("a non-POST returns 405 and does not write", async () => {
    await seedLiveCall();
    const before = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", buildRoomName("base", BASE, CALL));
    const result = await post(body, rooms, await signBody(body), "GET");
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(result.status).toBe(405);
    expect(rooms.existsChecks).toEqual([]);
    expect(after.data()).toEqual(before.data());
  });

  test("room_finished for a missing doc returns 200", async () => {
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", buildRoomName("base", "missing-base", "missing-call"));
    const result = await post(body, rooms, await signBody(body));
    expect(result.status).toBe(200);
    const call = await db.doc("bases/missing-base/calls/missing-call").get();
    expect(call.exists).toBe(false);
  });

  test("room_finished cancels ringing rings and leaves accepted ones", async () => {
    const roomName = await seedLiveCall();
    await db.doc(`bases/${BASE}/calls/${CALL}/rings/${BOB}`).set(ringDoc("ringing"));
    await db.doc(`bases/${BASE}/calls/${CALL}/rings/${CARA}`).set(ringDoc("accepted"));
    const caraBefore = (await db.doc(`bases/${BASE}/calls/${CALL}/rings/${CARA}`).get()).data();
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", roomName);

    const result = await post(body, rooms, await signBody(body));

    expect(result.status).toBe(200);
    const call = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    expect(call.get("status")).toBe("ended");
    expect(call.get("endedReason")).toBe("room_finished");
    const bob = await db.doc(`bases/${BASE}/calls/${CALL}/rings/${BOB}`).get();
    expect(bob.get("status")).toBe("cancelled");
    expect(bob.get("endedReason")).toBe("call_ended");
    expect(bob.get("ringCount")).toBe(1);
    expect(bob.get("ringerUid")).toBe(ALICE);
    expect((await db.doc(`bases/${BASE}/calls/${CALL}/rings/${CARA}`).get()).data()).toEqual(caraBefore);
  });

  test("a repeated room_finished cancels a ringing ring left behind", async () => {
    const roomName = buildRoomName("base", BASE, CALL);
    await db.doc(`bases/${BASE}/calls/${CALL}`).set({
      schemaVersion: 1,
      status: "ended",
      roomName,
      createdBy: ALICE,
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      endedAt: Timestamp.fromMillis(1_700_000_100_000),
      endedReason: "room_finished",
    });
    const before = await db.doc(`bases/${BASE}/calls/${CALL}`).get();
    await db.doc(`bases/${BASE}/calls/${CALL}/rings/${BOB}`).set(ringDoc("ringing"));
    const rooms = new FakeRooms();
    const body = eventBody("room_finished", roomName);

    const result = await post(body, rooms, await signBody(body));
    const after = await db.doc(`bases/${BASE}/calls/${CALL}`).get();

    expect(result.status).toBe(200);
    expectSameWrite(before, after);
    expect((await db.doc(`bases/${BASE}/calls/${CALL}/rings/${BOB}`).get()).get("status")).toBe(
      "cancelled",
    );
    expect((await db.doc(`bases/${BASE}/calls/${CALL}/rings/${BOB}`).get()).get("endedReason")).toBe(
      "call_ended",
    );
  });
});
