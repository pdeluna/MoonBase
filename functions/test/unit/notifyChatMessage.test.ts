import type { Messaging } from "firebase-admin/messaging";
import {
  AdminChatMessageSender,
  CHAT_ANDROID_TTL_MS,
  type AndroidChatMessage,
  type IosChatMessage,
} from "../../src/notifications/chatMessageSender";
import {
  CHAT_MUTE_FOREVER,
  chatMessagePreview,
  isChatMuted,
} from "../../src/notifications/notifyChatMessage";

describe("chatMessagePreview", () => {
  test("trims and cuts text at 200 with an ellipsis", () => {
    expect(chatMessagePreview({ text: "  hello  ", mediaPaths: [] })).toBe("hello");
    const long = "a".repeat(250);
    expect(chatMessagePreview({ text: long, mediaPaths: [] })).toBe(`${"a".repeat(200)}…`);
  });

  test("media and game fallbacks", () => {
    expect(
      chatMessagePreview({
        text: "",
        mediaPaths: ["bases/b/media/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee.mp4"],
      }),
    ).toBe("Sent a video");
    expect(
      chatMessagePreview({
        text: "   ",
        mediaPaths: ["bases/b/media/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee.jpg"],
      }),
    ).toBe("Sent a photo");
    expect(
      chatMessagePreview({
        text: "",
        mediaPaths: [
          "bases/b/media/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee.jpg",
          "bases/b/media/ffffffff-bbbb-4ccc-8ddd-eeeeeeeeeeee.jpg",
        ],
      }),
    ).toBe("Sent 2 photos");
    expect(
      chatMessagePreview({
        text: "Heads",
        mediaPaths: [],
        game: { kind: "coin", result: "heads" },
      }),
    ).toBe("Played a game");
  });

  test("multiple videos, mixed media, and empty fallback", () => {
    expect(
      chatMessagePreview({
        text: "",
        mediaPaths: [
          "bases/b/media/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee.mp4",
          "bases/b/media/ffffffff-bbbb-4ccc-8ddd-eeeeeeeeeeee.mp4",
        ],
      }),
    ).toBe("Sent 2 videos");
    expect(
      chatMessagePreview({
        text: "",
        mediaPaths: [
          "bases/b/media/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee.mp4",
          "bases/b/media/bbbbbbbb-bbbb-4ccc-8ddd-eeeeeeeeeeee.jpg",
          "bases/b/media/cccccccc-bbbb-4ccc-8ddd-eeeeeeeeeeee.jpg",
        ],
      }),
    ).toBe("Sent 3 attachments");
    expect(chatMessagePreview({ text: "", mediaPaths: [] })).toBe("Sent a message");
    expect(chatMessagePreview({})).toBe("Sent a message");
  });

  test("media with a caption uses a short label then the text", () => {
    const photo = "bases/b/media/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee.jpg";
    const video = "bases/b/media/aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee.mp4";
    expect(
      chatMessagePreview({ text: "sunset", mediaPaths: [photo] }),
    ).toBe("Photo — sunset");
    expect(
      chatMessagePreview({
        text: "trip",
        mediaPaths: [photo, photo, photo],
      }),
    ).toBe("3 photos — trip");
    expect(
      chatMessagePreview({ text: "clip", mediaPaths: [video] }),
    ).toBe("Video — clip");
    expect(
      chatMessagePreview({
        text: "dump",
        mediaPaths: [video, photo, photo],
      }),
    ).toBe("3 attachments — dump");
    const long = "a".repeat(250);
    const clipped = chatMessagePreview({ text: long, mediaPaths: [photo] });
    expect(clipped.startsWith("Photo — ")).toBe(true);
    expect(clipped.endsWith("…")).toBe(true);
    expect(clipped.length).toBe(201);
  });
});

describe("isChatMuted", () => {
  const now = new Date("2026-06-01T12:00:00.000Z");

  test("missing settings or expired mute are not muted", () => {
    expect(isChatMuted(null, now, { override: false })).toBe(false);
    expect(isChatMuted({}, now, { override: false })).toBe(false);
    expect(
      isChatMuted(
        { chatMutedUntil: new Date("2026-06-01T11:00:00.000Z") },
        now,
        { override: false },
      ),
    ).toBe(false);
  });

  test("an active mute and forever mute are muted", () => {
    expect(
      isChatMuted(
        { chatMutedUntil: new Date("2026-06-01T13:00:00.000Z") },
        now,
        { override: false },
      ),
    ).toBe(true);
    expect(
      isChatMuted({ chatMutedUntil: CHAT_MUTE_FOREVER }, now, { override: false }),
    ).toBe(true);
  });

  test("override beats an active mute", () => {
    expect(
      isChatMuted(
        { chatMutedUntil: new Date("2026-06-01T13:00:00.000Z") },
        now,
        { override: true },
      ),
    ).toBe(false);
  });
});

describe("AdminChatMessageSender payload shape", () => {
  const data = {
    type: "chat_message" as const,
    baseId: "base1",
    messageId: "msg1",
    baseName: "Family",
    senderName: "Ada",
    preview: "hello",
    recipientUid: "bob",
    sentAtMs: "1700000000000",
  };

  test("Android is a notification message with channel and tag", async () => {
    const title = "Family";
    const body = "Ada: hello";
    const android: AndroidChatMessage = {
      token: "token-android",
      devicePath: "users/bob/devices/phone",
      platform: "android",
      data,
      notification: { title, body },
      android: {
        priority: "high",
        ttl: CHAT_ANDROID_TTL_MS,
        notification: {
          channelId: "chat_messages_v1",
          tag: "base1",
          visibility: "private",
        },
      },
    };
    const sent: unknown[] = [];
    const messaging = {
      sendEach: async (batch: unknown[]) => {
        sent.push(batch);
        return { responses: [{ success: true }] };
      },
    } as unknown as Messaging;

    const result = await new AdminChatMessageSender(messaging).sendEach([android]);

    expect(result).toEqual([{ ok: true }]);
    expect(sent).toEqual([
      [
        {
          token: "token-android",
          notification: { title, body },
          data,
          android: {
            priority: "high",
            ttl: CHAT_ANDROID_TTL_MS,
            notification: {
              channelId: "chat_messages_v1",
              tag: "base1",
              visibility: "private",
            },
          },
        },
      ],
    ]);
    const mapped = (sent[0] as AndroidChatMessage[])[0];
    expect(mapped.android.notification.tag).toBe("base1");
    expect(mapped.android.notification.channelId).toBe("chat_messages_v1");
    expect(mapped).not.toHaveProperty("apns");
  });

  test("iOS is an APNs alert with category and thread-id", async () => {
    const body = "Ada: hello";
    const ios: IosChatMessage = {
      token: "token-ios",
      devicePath: "users/bob/devices/iphone",
      platform: "ios",
      data,
      notification: { title: "Family", body },
      apns: {
        headers: {
          "apns-push-type": "alert",
          "apns-priority": "10",
        },
        payload: {
          aps: {
            alert: { title: "Family", body },
            sound: "default",
            category: "CHAT_MESSAGE",
            "thread-id": "base1",
          },
        },
      },
    };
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

    const result = await new AdminChatMessageSender(messaging).sendEach([ios, ios]);

    expect(result).toEqual([
      { ok: true },
      { ok: false, code: "messaging/invalid-registration-token" },
    ]);
    expect(sent).toEqual([
      [
        {
          token: "token-ios",
          notification: { title: "Family", body },
          data,
          apns: ios.apns,
        },
        {
          token: "token-ios",
          notification: { title: "Family", body },
          data,
          apns: ios.apns,
        },
      ],
    ]);
  });
});
