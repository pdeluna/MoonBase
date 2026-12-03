import { randomInt } from "node:crypto";
import type { GameRequest } from "./input";

// Returns an integer in [0, maxExclusive). Tests inject a scripted one.
export type Rng = (maxExclusive: number) => number;

// Uniform and cryptographically secure. Never use Math.random here.
export const secureRng: Rng = (maxExclusive) => randomInt(maxExclusive);

// The `game` map stored on a server-written message.
export type StoredGame = { source: "server"; prompt?: string } & (
  | {
      kind: "coin";
      input: Record<string, never>;
      result: { face: "heads" | "tails" };
    }
  | {
      kind: "dice";
      input: { count: number; sides: number };
      result: { rolls: number[]; total: number };
    }
  | {
      kind: "pick";
      input: { options: string[] };
      result: { index: number; choice: string };
    }
);

export function rollGame(request: GameRequest, rng: Rng = secureRng): StoredGame {
  // Firestore rejects `undefined` values, so add `prompt` only when present.
  const base =
    request.prompt === undefined
      ? { source: "server" as const }
      : { source: "server" as const, prompt: request.prompt };

  switch (request.kind) {
    case "coin":
      return {
        ...base,
        kind: "coin",
        input: {},
        result: { face: rng(2) === 0 ? "heads" : "tails" },
      };
    case "dice": {
      const rolls = Array.from(
        { length: request.count },
        () => rng(request.sides) + 1,
      );
      return {
        ...base,
        kind: "dice",
        input: { count: request.count, sides: request.sides },
        result: { rolls, total: rolls.reduce((sum, r) => sum + r, 0) },
      };
    }
    case "pick": {
      const index = rng(request.options.length);
      return {
        ...base,
        kind: "pick",
        input: { options: request.options },
        result: { index, choice: request.options[index] },
      };
    }
  }
}
