import type { Firestore } from "firebase-admin/firestore";
import {
  CallError,
  joinCall,
  parseJoinCallInput,
  type JoinCallDeps,
} from "../../src/calls/joinCall";
import type { RoomGateway } from "../../src/calls/roomGateway";

function unusedDb(): Firestore {
  return new Proxy({} as Firestore, {
    get() {
      throw new Error("Firestore should not be used");
    },
  });
}

const rooms: RoomGateway = {
  roomExists: async () => {
    throw new Error("LiveKit should not be used");
  },
  createRoom: async () => {
    throw new Error("LiveKit should not be used");
  },
  listParticipantIdentities: async () => {
    throw new Error("LiveKit should not be used");
  },
};

function deps(uid: string | null, input: unknown): JoinCallDeps {
  return {
    db: unusedDb(),
    rooms,
    tokens: {
      apiKey: "test-key",
      apiSecret: "test-secret",
      url: "wss://example.livekit.cloud",
      ttlSeconds: 60,
    },
    uid,
    input,
  };
}

describe("parseJoinCallInput", () => {
  test("accepts a base scope with and without callId", () => {
    expect(parseJoinCallInput({ scope: { type: "base", id: "base1" } })).toEqual({
      baseId: "base1",
    });
    expect(
      parseJoinCallInput({ scope: { type: "base", id: "base1" }, callId: "call1" }),
    ).toEqual({ baseId: "base1", callId: "call1" });
  });

  test("rejects a non-base scope, a bad shape, and a colon in an id", () => {
    expect(parseJoinCallInput(null)).toBeNull();
    expect(parseJoinCallInput({})).toBeNull();
    expect(parseJoinCallInput({ scope: { type: "conversation", id: "c1" } })).toBeNull();
    expect(parseJoinCallInput({ scope: { type: "base", id: "" } })).toBeNull();
    expect(parseJoinCallInput({ scope: { type: "base", id: "a:b" } })).toBeNull();
    expect(
      parseJoinCallInput({ scope: { type: "base", id: "base1" }, callId: "" }),
    ).toBeNull();
    expect(
      parseJoinCallInput({ scope: { type: "base", id: "base1" }, callId: "a:b" }),
    ).toBeNull();
    expect(
      parseJoinCallInput({ scope: { type: "base", id: "base1" }, callId: 1 }),
    ).toBeNull();
  });

  test("rejects a slash in a base id or call id", () => {
    expect(parseJoinCallInput({ scope: { type: "base", id: "a/b" } })).toBeNull();
    expect(
      parseJoinCallInput({ scope: { type: "base", id: "base1" }, callId: "a/b" }),
    ).toBeNull();
  });
});

describe("joinCall input errors", () => {
  test("unauthenticated wins over a bad body", async () => {
    const error = await joinCall(deps(null, {})).catch((err: unknown) => err);
    expect(error).toBeInstanceOf(CallError);
    expect(error).toMatchObject({ code: "unauthenticated", message: "unauthenticated" });
  });

  test("bad input and an unsupported scope are invalid-argument", async () => {
    const bad = await joinCall(deps("uid", { scope: { type: "base" } })).catch(
      (err: unknown) => err,
    );
    const scope = await joinCall(
      deps("uid", { scope: { type: "conversation", id: "c1" } }),
    ).catch((err: unknown) => err);
    expect(bad).toMatchObject({ code: "invalid-argument", message: "invalid-argument" });
    expect(scope).toMatchObject({ code: "invalid-argument", message: "invalid-argument" });
  });
});
