import { Timestamp } from "firebase-admin/firestore";
import { CallError } from "../../src/calls/joinCall";
import {
  RING_ALL_COOLDOWN_MS,
  RING_TTL_MS,
  ringCall,
  type RingCallDeps,
  type RingMessage,
} from "../../src/calls/ringCall";
import { buildRoomName } from "../../src/calls/roomName";
import type { DeviceSendResult } from "../../src/notifications/sendToDevices";
import { clearFirestore, emulatorDb, FakeRooms } from "./helpers";

const ALICE = "alice";
const BOB = "bob";
const CARA = "cara";
const DAN = "dan";
const BASE = "base1";
const CALL = "call1";
const NOW = new Date("2026-11-30T15:00:00.000Z");
const EXPIRES_MS = NOW.getTime() + RING_TTL_MS;

const db = emulatorDb();

class FakeSender {
  readonly calls: RingMessage[][] = [];
  resultFor: (message: RingMessage) => DeviceSendResult = () => ({ ok: true });

  async sendEach(messages: RingMessage[]): Promise<DeviceSendResult[]> {
    this.calls.push(messages);
    return messages.map((message) => this.resultFor(message));
  }

  get messages(): RingMessage[] {
    return this.calls.flat();
  }
}

function devicePath(uid: string, deviceId: string): string {
  return `users/${uid}/devices/${deviceId}`;
}

function ringPath(uid: string): string {
  return `bases/${BASE}/calls/${CALL}/rings/${uid}`;
}

async function seedBase(members: string[], name: string | null = "Family"): Promise<void> {
  const data: Record<string, unknown> = {
    ownerUid: ALICE,
    memberUids: members,
    createdAt: Timestamp.fromMillis(NOW.getTime() - 60_000),
    schemaVersion: 1,
  };
  if (name !== null) data.name = name;
  await db.doc(`bases/${BASE}`).set(data);
}

async function seedCall(status = "live"): Promise<string> {
  const roomName = buildRoomName("base", BASE, CALL);
  await db.doc(`bases/${BASE}/calls/${CALL}`).set({
    schemaVersion: 1,
    status,
    roomName,
    createdBy: ALICE,
    createdAt: Timestamp.fromMillis(NOW.getTime() - 60_000),
    endedAt: null,
    endedReason: null,
  });
  return roomName;
}

async function seedUser(uid: string, nickname: string): Promise<void> {
  await db.doc(`users/${uid}`).set({
    nickname,
    themeMode: "light",
    createdAt: Timestamp.fromMillis(NOW.getTime() - 60_000),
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
    updatedAt: Timestamp.fromMillis(NOW.getTime() - 60_000),
    schemaVersion: 1,
  });
}

async function seedRing(
  uid: string,
  status: string,
  ringCount = 1,
  expiresAtMs = EXPIRES_MS,
): Promise<void> {
  await db.doc(ringPath(uid)).set({
    ringerUid: ALICE,
    status,
    ringCount,
    createdAt: Timestamp.fromMillis(NOW.getTime() - 60_000),
    expiresAt: Timestamp.fromMillis(expiresAtMs),
    updatedAt: Timestamp.fromMillis(NOW.getTime() - 60_000),
    schemaVersion: 1,
  });
}

function roomsWith(roomName: string, identities: readonly string[]): FakeRooms {
  const rooms = new FakeRooms([roomName]);
  rooms.setParticipants(roomName, identities);
  return rooms;
}

function ringInput(target: { kind: "member"; uid: string } | { kind: "base" }, action = "ring") {
  return {
    scope: { type: "base", id: BASE },
    callId: CALL,
    action,
    target,
  };
}

function deps(overrides: Partial<RingCallDeps> & Pick<RingCallDeps, "rooms" | "sender" | "input">): RingCallDeps {
  return {
    db,
    uid: ALICE,
    now: NOW,
    ...overrides,
  };
}

async function catchError(run: () => Promise<unknown>): Promise<CallError> {
  try {
    await run();
  } catch (err: unknown) {
    expect(err).toBeInstanceOf(CallError);
    return err as CallError;
  }
  throw new Error("expected CallError");
}

beforeEach(async () => {
  await clearFirestore();
});

describe("ringCall", () => {
  test("a caller who is not in the room is refused", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    const error = await catchError(() =>
      ringCall(deps({
        rooms: roomsWith(roomName, [BOB]),
        sender: new FakeSender(),
        input: ringInput({ kind: "member", uid: BOB }),
      })),
    );

    expect(error.code).toBe("permission-denied");
    expect(error.message).toBe("permission-denied");
    expect((await db.doc(ringPath(BOB)).get()).exists).toBe(false);
  });

  test("a non-member is refused before LiveKit is asked", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    const rooms = roomsWith(roomName, [CARA]);
    const error = await catchError(() =>
      ringCall(deps({
        rooms,
        sender: new FakeSender(),
        uid: CARA,
        input: ringInput({ kind: "member", uid: BOB }),
      })),
    );

    expect(error.code).toBe("permission-denied");
    expect(rooms.participantChecks).toEqual([]);
    expect((await db.doc(ringPath(BOB)).get()).exists).toBe(false);
  });

  test("a call that is not live is refused", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall("ended");
    const rooms = roomsWith(roomName, [ALICE]);
    const error = await catchError(() =>
      ringCall(deps({
        rooms,
        sender: new FakeSender(),
        input: ringInput({ kind: "member", uid: BOB }),
      })),
    );

    expect(error.code).toBe("failed-precondition");
    expect(error.message).toBe("call-ended");
    expect(rooms.participantChecks).toEqual([]);
  });

  test("a direct ring of the caller or of someone already in the room is not a target", async () => {
    await seedBase([ALICE, BOB, CARA]);
    const roomName = await seedCall();
    const rooms = roomsWith(roomName, [ALICE, BOB]);
    const sender = new FakeSender();

    const caller = await catchError(() =>
      ringCall(deps({
        rooms,
        sender,
        input: ringInput({ kind: "member", uid: ALICE }),
      })),
    );
    const present = await catchError(() =>
      ringCall(deps({
        rooms,
        sender,
        input: ringInput({ kind: "member", uid: BOB }),
      })),
    );

    expect(caller.code).toBe("failed-precondition");
    expect(caller.message).toBe("not-a-ring-target");
    expect(present.code).toBe("failed-precondition");
    expect(present.message).toBe("not-a-ring-target");
    expect(sender.calls).toEqual([]);
    expect((await db.doc(ringPath(ALICE)).get()).exists).toBe(false);
    expect((await db.doc(ringPath(BOB)).get()).exists).toBe(false);
  });

  test("one member is rung", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    await seedUser(ALICE, "Ada");
    await seedDevice(BOB, "phone", "token-bob");
    const sender = new FakeSender();

    const result = await ringCall(deps({
      rooms: roomsWith(roomName, [ALICE]),
      sender,
      input: ringInput({ kind: "member", uid: BOB }),
    }));

    expect(result).toEqual({
      targets: [{ uid: BOB, outcome: "ringing", devices: 1 }],
    });
    const ring = await db.doc(ringPath(BOB)).get();
    expect(ring.get("status")).toBe("ringing");
    expect(ring.get("ringCount")).toBe(1);
    expect(ring.get("ringerUid")).toBe(ALICE);
    expect(ring.get("schemaVersion")).toBe(1);
    expect(ring.get("expiresAt").toMillis()).toBe(EXPIRES_MS);
    expect((await db.doc(`bases/${BASE}/calls/${CALL}`).get()).get("lastRingAllAt")).toBeUndefined();
  });

  test("ringing the base excludes the caller and people already in the room", async () => {
    await seedBase([ALICE, BOB, CARA, DAN]);
    const roomName = await seedCall();
    await seedDevice(CARA, "phone", "token-cara");
    const sender = new FakeSender();

    const result = await ringCall(deps({
      rooms: roomsWith(roomName, [ALICE, BOB]),
      sender,
      input: ringInput({ kind: "base" }),
    }));

    expect(result).toEqual({
      targets: [
        { uid: CARA, outcome: "ringing", devices: 1 },
        { uid: DAN, outcome: "ringing", devices: 0 },
      ],
    });
    expect((await db.doc(ringPath(ALICE)).get()).exists).toBe(false);
    expect((await db.doc(ringPath(BOB)).get()).exists).toBe(false);
    expect((await db.doc(ringPath(CARA)).get()).exists).toBe(true);
    expect((await db.doc(ringPath(DAN)).get()).exists).toBe(true);
    expect(sender.messages.map((message) => message.token)).toEqual(["token-cara"]);
    expect((await db.doc(`bases/${BASE}/calls/${CALL}`).get()).get("lastRingAllAt").toMillis()).toBe(
      NOW.getTime(),
    );
  });

  test("a second ring while the first is still ringing does not write or send", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    await seedDevice(BOB, "phone", "token-bob");
    const rooms = roomsWith(roomName, [ALICE]);
    await ringCall(deps({
      rooms,
      sender: new FakeSender(),
      input: ringInput({ kind: "member", uid: BOB }),
    }));
    const before = (await db.doc(ringPath(BOB)).get()).data();
    const sender = new FakeSender();

    const result = await ringCall(deps({
      rooms,
      sender,
      input: ringInput({ kind: "member", uid: BOB }),
    }));

    expect(result).toEqual({
      targets: [{ uid: BOB, outcome: "already_ringing", devices: 0 }],
    });
    expect((await db.doc(ringPath(BOB)).get()).data()).toEqual(before);
    expect(sender.calls).toEqual([]);
  });

  test("an expired ring can be rung again and counts toward 3", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    const rooms = roomsWith(roomName, [ALICE]);
    await ringCall(deps({
      rooms,
      sender: new FakeSender(),
      input: ringInput({ kind: "member", uid: BOB }),
    }));
    const later = new Date(EXPIRES_MS);

    const result = await ringCall(deps({
      rooms,
      sender: new FakeSender(),
      input: ringInput({ kind: "member", uid: BOB }),
      now: later,
    }));

    expect(result.targets).toEqual([{ uid: BOB, outcome: "ringing", devices: 0 }]);
    const ring = await db.doc(ringPath(BOB)).get();
    expect(ring.get("ringCount")).toBe(2);
    expect(ring.get("expiresAt").toMillis()).toBe(later.getTime() + RING_TTL_MS);
  });

  test("a fourth ring is refused once three have been used", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    const rooms = roomsWith(roomName, [ALICE]);
    let at = NOW;
    for (let attempt = 0; attempt < 3; attempt += 1) {
      const result = await ringCall(deps({
        rooms,
        sender: new FakeSender(),
        input: ringInput({ kind: "member", uid: BOB }),
        now: at,
      }));
      expect(result.targets[0].outcome).toBe("ringing");
      at = new Date(at.getTime() + RING_TTL_MS);
    }
    const before = (await db.doc(ringPath(BOB)).get()).data();
    const sender = new FakeSender();

    const result = await ringCall(deps({
      rooms,
      sender,
      input: ringInput({ kind: "member", uid: BOB }),
      now: at,
    }));

    expect(result).toEqual({
      targets: [{ uid: BOB, outcome: "limit_reached", devices: 0 }],
    });
    expect((await db.doc(ringPath(BOB)).get()).data()).toEqual(before);
    expect(before?.ringCount).toBe(3);
    expect(sender.calls).toEqual([]);
  });

  test("ringing everyone again within 2 minutes is on cooldown, and exactly 2 minutes is allowed", async () => {
    await seedBase([ALICE, CARA]);
    const roomName = await seedCall();
    const rooms = roomsWith(roomName, [ALICE]);
    const input = ringInput({ kind: "base" });
    await ringCall(deps({ rooms, sender: new FakeSender(), input }));

    const tooSoon = new Date(NOW.getTime() + RING_ALL_COOLDOWN_MS - 1);
    const blocked = await catchError(() =>
      ringCall(deps({
        rooms,
        sender: new FakeSender(),
        input,
        now: tooSoon,
      })),
    );
    expect(blocked.code).toBe("resource-exhausted");
    expect(blocked.message).toBe("ring-all-cooldown");
    expect((await db.doc(ringPath(CARA)).get()).get("ringCount")).toBe(1);

    const allowedAt = new Date(NOW.getTime() + RING_ALL_COOLDOWN_MS);
    const allowed = await ringCall(deps({
      rooms,
      sender: new FakeSender(),
      input,
      now: allowedAt,
    }));
    expect(allowed.targets).toEqual([{ uid: CARA, outcome: "ringing", devices: 0 }]);
    expect((await db.doc(ringPath(CARA)).get()).get("ringCount")).toBe(2);
    expect((await db.doc(`bases/${BASE}/calls/${CALL}`).get()).get("lastRingAllAt").toMillis()).toBe(
      allowedAt.getTime(),
    );
  });

  test("the ring payload is data-only and carries the call, the names, and the same expiry", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    await seedUser(ALICE, "  Ada  ");
    await seedDevice(BOB, "phone", "token-bob");
    await seedDevice(BOB, "ios", "token-ios", "ios");
    const sender = new FakeSender();

    const result = await ringCall(deps({
      rooms: roomsWith(roomName, [ALICE]),
      sender,
      input: ringInput({ kind: "member", uid: BOB }),
    }));

    expect(result.targets).toEqual([{ uid: BOB, outcome: "ringing", devices: 1 }]);
    expect(sender.messages).toEqual([
      {
        token: "token-bob",
        devicePath: devicePath(BOB, "phone"),
        data: {
          type: "ring",
          baseId: BASE,
          callId: CALL,
          callerName: "Ada",
          baseName: "Family",
          expiresAt: String(EXPIRES_MS),
        },
        android: { priority: "high", ttl: 30000 },
      },
    ]);
  });

  test("a target with no devices is still ringing, with devices 0", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    const sender = new FakeSender();

    const result = await ringCall(deps({
      rooms: roomsWith(roomName, [ALICE]),
      sender,
      input: ringInput({ kind: "member", uid: BOB }),
    }));

    expect(result).toEqual({
      targets: [{ uid: BOB, outcome: "ringing", devices: 0 }],
    });
    expect((await db.doc(ringPath(BOB)).get()).get("status")).toBe("ringing");
    expect(sender.calls).toEqual([]);
  });

  test("a missing nickname is Someone", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    await seedDevice(BOB, "phone", "token-bob");
    const sender = new FakeSender();

    await ringCall(deps({
      rooms: roomsWith(roomName, [ALICE]),
      sender,
      input: ringInput({ kind: "member", uid: BOB }),
    }));

    expect(sender.messages[0].data.callerName).toBe("Someone");
  });

  test("a dead token deletes that device doc and the ring stays ringing", async () => {
    await seedBase([ALICE, BOB]);
    const roomName = await seedCall();
    await seedDevice(BOB, "phone", "token-bob");
    const sender = new FakeSender();
    sender.resultFor = () => ({
      ok: false,
      code: "messaging/registration-token-not-registered",
    });

    const result = await ringCall(deps({
      rooms: roomsWith(roomName, [ALICE]),
      sender,
      input: ringInput({ kind: "member", uid: BOB }),
    }));

    expect(result.targets).toEqual([{ uid: BOB, outcome: "ringing", devices: 1 }]);
    expect((await db.doc(ringPath(BOB)).get()).get("status")).toBe("ringing");
    expect((await db.doc(devicePath(BOB, "phone")).get()).exists).toBe(false);
  });

  test("cancel sets ringing docs to cancelled and leaves accepted ones", async () => {
    await seedBase([ALICE, BOB, CARA]);
    const roomName = await seedCall();
    await seedRing(BOB, "ringing");
    await seedRing(CARA, "accepted");
    const beforeCara = (await db.doc(ringPath(CARA)).get()).data();
    const sender = new FakeSender();

    const result = await ringCall(deps({
      rooms: roomsWith(roomName, [ALICE, BOB]),
      sender,
      input: ringInput({ kind: "base" }, "cancel"),
    }));

    expect(result).toEqual({
      targets: [{ uid: BOB, outcome: "cancelled", devices: 0 }],
    });
    const bob = await db.doc(ringPath(BOB)).get();
    expect(bob.get("status")).toBe("cancelled");
    expect(bob.get("endedReason")).toBe("cancelled");
    expect(bob.get("ringCount")).toBe(1);
    expect(bob.get("ringerUid")).toBe(ALICE);
    expect((bob.get("expiresAt") as Timestamp).toMillis()).toBe(EXPIRES_MS);
    expect((await db.doc(ringPath(CARA)).get()).data()).toEqual(beforeCara);
    expect(sender.calls).toEqual([]);
  });
});
