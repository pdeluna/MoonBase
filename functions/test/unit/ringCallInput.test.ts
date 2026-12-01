import { parseRingCallInput } from "../../src/calls/ringCall";

const valid = {
  scope: { type: "base", id: "base1" },
  callId: "call1",
  action: "ring",
  target: { kind: "member", uid: "bob" },
};

describe("parseRingCallInput", () => {
  test("rejects a slash in a base id, call id, or target uid", () => {
    expect(parseRingCallInput({
      ...valid,
      scope: { type: "base", id: "a/b" },
    })).toBeNull();
    expect(parseRingCallInput({ ...valid, callId: "a/b" })).toBeNull();
    expect(parseRingCallInput({
      ...valid,
      target: { kind: "member", uid: "a/b" },
    })).toBeNull();
  });
});
