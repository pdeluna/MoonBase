import type { Messaging } from "firebase-admin/messaging";
import type { RingCancelMessage } from "../../src/calls/onRingStatusChanged";
import type { RingMessage } from "../../src/calls/ringCall";
import { AdminRingCancelSender, AdminRingSender } from "../../src/notifications/ringSender";

const message: RingMessage = {
  token: "token-bob",
  devicePath: "users/bob/devices/phone",
  data: {
    type: "ring",
    baseId: "base1",
    callId: "call1",
    callerName: "Ada",
    baseName: "Family",
    expiresAt: "1700000030000",
  },
  android: { priority: "high", ttl: 30000 },
};

describe("AdminRingSender", () => {
  test("a ring is data-only, high priority, and expires in 30 seconds", async () => {
    const sent: unknown[] = [];
    const messaging = {
      sendEach: async (batch: unknown[]) => {
        sent.push(batch);
        return {
          responses: [
            { success: true },
            { success: false, error: { code: "messaging/invalid-registration-token" } },
          ],
        };
      },
    } as unknown as Messaging;

    const result = await new AdminRingSender(messaging).sendEach([message, message]);

    expect(result).toEqual([
      { ok: true },
      { ok: false, code: "messaging/invalid-registration-token" },
    ]);
    expect(sent).toEqual([
      [
        {
          token: "token-bob",
          data: message.data,
          android: { priority: "high", ttl: 30000 },
        },
        {
          token: "token-bob",
          data: message.data,
          android: { priority: "high", ttl: 30000 },
        },
      ],
    ]);
  });

  test("a ring cancel is data-only and passes expiresAt through", async () => {
    const cancel: RingCancelMessage = {
      token: "token-bob",
      devicePath: "users/bob/devices/phone",
      data: {
        type: "ring_cancel",
        baseId: "base1",
        callId: "call1",
        expiresAt: "1700000030000",
        reason: "cancelled",
      },
      android: { priority: "high", ttl: 30000 },
    };
    const sent: unknown[] = [];
    const messaging = {
      sendEach: async (batch: unknown[]) => {
        sent.push(batch);
        return { responses: [{ success: true }] };
      },
    } as unknown as Messaging;

    const result = await new AdminRingCancelSender(messaging).sendEach([cancel]);

    expect(result).toEqual([{ ok: true }]);
    expect(sent).toEqual([
      [
        {
          token: "token-bob",
          data: cancel.data,
          android: { priority: "high", ttl: 30000 },
        },
      ],
    ]);
  });
});
