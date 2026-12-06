import { Timestamp } from "firebase-admin/firestore";
import { CHAT_MUTE_FOREVER } from "../../src/notifications/notifyChatMessage";
import {
  chatMutedUntilForChoice,
  parseSetChatMuteInput,
} from "../../src/notifications/setChatMute";

describe("parseSetChatMuteInput", () => {
  test("accepts hour choices, forever, and off", () => {
    expect(parseSetChatMuteInput({ baseId: "base1", choice: 1 })).toEqual({
      baseId: "base1",
      choice: 1,
    });
    expect(parseSetChatMuteInput({ baseId: " base1 ", choice: 8 })).toEqual({
      baseId: "base1",
      choice: 8,
    });
    expect(parseSetChatMuteInput({ baseId: "base1", choice: "forever" })).toEqual({
      baseId: "base1",
      choice: "forever",
    });
    expect(parseSetChatMuteInput({ baseId: "base1", choice: "off" })).toEqual({
      baseId: "base1",
      choice: "off",
    });
    expect(parseSetChatMuteInput({ baseId: "base1", choice: "2" })).toEqual({
      baseId: "base1",
      choice: 2,
    });
  });

  test("rejects bad input", () => {
    expect(parseSetChatMuteInput(null)).toBeNull();
    expect(parseSetChatMuteInput({})).toBeNull();
    expect(parseSetChatMuteInput({ baseId: "", choice: 1 })).toBeNull();
    expect(parseSetChatMuteInput({ baseId: "base1", choice: 3 })).toBeNull();
    expect(parseSetChatMuteInput({ baseId: "base1", choice: "mute" })).toBeNull();
    expect(parseSetChatMuteInput({ baseId: 1, choice: 1 })).toBeNull();
  });
});

describe("chatMutedUntilForChoice", () => {
  const now = Timestamp.fromMillis(1_700_000_000_000);

  test("hours add from the server now", () => {
    expect(chatMutedUntilForChoice(1, now)?.toMillis()).toBe(
      1_700_000_000_000 + 60 * 60 * 1000,
    );
    expect(chatMutedUntilForChoice(4, now)?.toMillis()).toBe(
      1_700_000_000_000 + 4 * 60 * 60 * 1000,
    );
  });

  test("forever and off", () => {
    expect(chatMutedUntilForChoice("forever", now)?.toDate()).toEqual(
      CHAT_MUTE_FOREVER,
    );
    expect(chatMutedUntilForChoice("off", now)).toBeNull();
  });
});
