import { Timestamp } from "firebase-admin/firestore";
import { locationRequestFanOut } from "../../src/notifications/notifyLocationRequest";

const at = Timestamp.fromMillis(1_700_000_000_000);

describe("locationRequestFanOut", () => {
  test("a new requestedAt fans out", () => {
    expect(locationRequestFanOut(undefined, at)).toBe(true);
    expect(locationRequestFanOut(Timestamp.fromMillis(at.toMillis() - 1), at)).toBe(true);
  });

  test("a missing time, a delete, or the same time does not", () => {
    expect(locationRequestFanOut(undefined, undefined)).toBe(false);
    expect(locationRequestFanOut(at, undefined)).toBe(false);
    expect(locationRequestFanOut(at, at)).toBe(false);
  });
});
