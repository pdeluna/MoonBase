import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { normalizeGameRequest, parsePlayChatGameInput } from "../../src/chatGames/input";
import { rollGame, secureRng, type Rng } from "../../src/chatGames/roll";
import { fallbackText } from "../../src/chatGames/summary";

interface Case {
  name: string;
  request: unknown;
  wireOnly?: boolean;
}

const cases = JSON.parse(
  readFileSync(resolve(__dirname, "../../../fixtures/chat_game_cases.json"), "utf8"),
) as { valid: Case[]; invalid: Case[] };

function scripted(values: number[]): Rng {
  let i = 0;
  return (max) => {
    const v = values[i++];
    if (v === undefined || v < 0 || v >= max) {
      throw new Error(`scripted ${v} out of range for ${max}`);
    }
    return v;
  };
}

const REQUEST_ID = "3f1c2a9e-8b7d-4c6e-9a5f-1e2d3c4b5a69";

describe("shared cases", () => {
  test.each(cases.valid.map((c) => [c.name, c.request]))("valid: %s", (_name, request) => {
    expect(normalizeGameRequest(request)).not.toBeNull();
  });
  test.each(cases.invalid.map((c) => [c.name, c.request]))("invalid: %s", (_name, request) => {
    expect(normalizeGameRequest(request)).toBeNull();
  });
});

describe("normalizeGameRequest", () => {
  test("trims options and the prompt; blank prompt becomes absent", () => {
    expect(normalizeGameRequest({ kind: "pick", options: ["  Tacos ", "Pizza"], prompt: "  " }))
      .toEqual({ kind: "pick", options: ["Tacos", "Pizza"] });
    expect(normalizeGameRequest({ kind: "coin", prompt: " Dishes? " }))
      .toEqual({ kind: "coin", prompt: "Dishes?" });
  });

  test("rejects non-integer dice", () => {
    expect(normalizeGameRequest({ kind: "dice", count: 1.5, sides: 6 })).toBeNull();
    expect(normalizeGameRequest({ kind: "dice", count: "2", sides: 6 })).toBeNull();
  });
});

describe("parsePlayChatGameInput", () => {
  const request = { kind: "coin" };
  test("accepts a UUID v4 request id and a plain base id", () => {
    expect(parsePlayChatGameInput({ baseId: "base1", requestId: REQUEST_ID, request })).not.toBeNull();
  });
  test("rejects a bad request id or a base id with a slash", () => {
    expect(parsePlayChatGameInput({ baseId: "base1", requestId: "nope", request })).toBeNull();
    expect(parsePlayChatGameInput({ baseId: "a/b", requestId: REQUEST_ID, request })).toBeNull();
  });
});

describe("rollGame", () => {
  test("coin: 0 is heads, 1 is tails", () => {
    expect(rollGame({ kind: "coin" }, scripted([0])).result).toEqual({ face: "heads" });
    expect(rollGame({ kind: "coin" }, scripted([1])).result).toEqual({ face: "tails" });
  });
  test("dice: scripted 2 and 4 on 2d6 roll 3 and 5", () => {
    const game = rollGame({ kind: "dice", count: 2, sides: 6 }, scripted([2, 4]));
    expect(game).toEqual({
      source: "server",
      kind: "dice",
      input: { count: 2, sides: 6 },
      result: { rolls: [3, 5], total: 8 },
    });
  });
  test("pick: chosen option matches the index", () => {
    const game = rollGame({ kind: "pick", options: ["A", "B", "C"] }, scripted([1]));
    expect(game.result).toEqual({ index: 1, choice: "B" });
  });
  test("no prompt key when there is no prompt", () => {
    expect("prompt" in rollGame({ kind: "coin" }, scripted([0]))).toBe(false);
  });
  test("secure rng stays in range", () => {
    for (let i = 0; i < 500; i++) {
      const game = rollGame({ kind: "dice", count: 1, sides: 20 }, secureRng);
      if (game.kind !== "dice") throw new Error("expected dice");
      expect(game.result.rolls[0]).toBeGreaterThanOrEqual(1);
      expect(game.result.rolls[0]).toBeLessThanOrEqual(20);
    }
  });
});

// Same strings as test/features/chat/domain/game_summary_test.dart.
describe("fallbackText", () => {
  test("coin", () => {
    expect(fallbackText(rollGame({ kind: "coin" }, scripted([0])))).toBe("🪙 Flipped a coin: Heads");
  });
  test("two dice", () => {
    expect(fallbackText(rollGame({ kind: "dice", count: 2, sides: 6 }, scripted([2, 4]))))
      .toBe("🎲 Rolled 2d6: 3 + 5 = 8");
  });
  test("one die", () => {
    expect(fallbackText(rollGame({ kind: "dice", count: 1, sides: 20 }, scripted([16]))))
      .toBe("🎲 Rolled 1d20: 17");
  });
  test("pick with prompt", () => {
    const game = rollGame(
      { kind: "pick", options: ["Tacos", "Pizza", "Sushi"], prompt: "Dinner?" },
      scripted([0]),
    );
    expect(fallbackText(game)).toBe("Dinner? — 🎯 Picked Tacos from 3 options");
  });
});
