import { RECONCILE_GRACE_MS } from "../../src/calls/joinCall";
import { buildRoomName, parseRoomName } from "../../src/calls/roomName";

describe("room names", () => {
  test("builds and parses a base room", () => {
    const name = buildRoomName("base", "base1", "call1");
    expect(name).toBe("base:base1:call1");
    expect(parseRoomName(name)).toEqual({
      scopeType: "base",
      scopeId: "base1",
      callId: "call1",
    });
  });

  test("rejects an unimplemented prefix", () => {
    expect(parseRoomName("conversation:conv1:call1")).toBeNull();
  });

  test("rejects the wrong number of segments and empty segments", () => {
    expect(parseRoomName("base:only")).toBeNull();
    expect(parseRoomName("base:a:b:c")).toBeNull();
    expect(parseRoomName("base::call1")).toBeNull();
    expect(parseRoomName("base:base1:")).toBeNull();
    expect(parseRoomName("")).toBeNull();
  });

  test("reconcile grace is two minutes", () => {
    expect(RECONCILE_GRACE_MS).toBe(2 * 60 * 1000);
  });
});
