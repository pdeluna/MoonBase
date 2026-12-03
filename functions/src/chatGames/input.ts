import { isSegment } from "../calls/ids";
import {
  ALLOWED_SIDES,
  MAX_DICE,
  MAX_OPTION_LENGTH,
  MAX_OPTIONS,
  MAX_PROMPT_LENGTH,
  MIN_DICE,
  MIN_OPTIONS,
} from "./limits";

export type GameRequest =
  | { kind: "coin"; prompt?: string }
  | { kind: "dice"; count: number; sides: number; prompt?: string }
  | { kind: "pick"; options: string[]; prompt?: string };

export interface PlayChatGameInput {
  baseId: string;
  requestId: string;
  request: GameRequest;
}

// Dart's Uuid().v4() output. Lower or upper case accepted.
const UUID_V4 =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

// Mirrors normalizeGameRequest in lib/features/chat/domain/game_limits.dart:
// trims the prompt and options, turns a blank prompt into no prompt, and
// returns null for anything outside the limits.
export function normalizeGameRequest(raw: unknown): GameRequest | null {
  if (typeof raw !== "object" || raw === null) return null;
  const r = raw as Record<string, unknown>;

  let prompt: string | undefined;
  if (r.prompt !== undefined && r.prompt !== null) {
    if (typeof r.prompt !== "string") return null;
    const trimmed = r.prompt.trim();
    if (trimmed.length > MAX_PROMPT_LENGTH) return null;
    prompt = trimmed.length > 0 ? trimmed : undefined;
  }
  const withPrompt = <T extends object>(g: T): T | (T & { prompt: string }) =>
    prompt === undefined ? g : { ...g, prompt };

  switch (r.kind) {
    case "coin":
      return withPrompt({ kind: "coin" as const });

    case "dice": {
      const count = r.count;
      const sides = r.sides;
      if (typeof count !== "number" || !Number.isInteger(count)) return null;
      if (typeof sides !== "number" || !Number.isInteger(sides)) return null;
      if (count < MIN_DICE || count > MAX_DICE) return null;
      if (!ALLOWED_SIDES.includes(sides)) return null;
      return withPrompt({ kind: "dice" as const, count, sides });
    }

    case "pick": {
      if (!Array.isArray(r.options)) return null;
      if (!r.options.every((o): o is string => typeof o === "string")) return null;
      const options = (r.options as string[]).map((o) => o.trim());
      if (options.length < MIN_OPTIONS || options.length > MAX_OPTIONS) return null;
      if (options.some((o) => o.length === 0 || o.length > MAX_OPTION_LENGTH)) {
        return null;
      }
      const seen = new Set<string>();
      for (const o of options) {
        const key = o.toLowerCase();
        if (seen.has(key)) return null;
        seen.add(key);
      }
      return withPrompt({ kind: "pick" as const, options });
    }

    default:
      return null;
  }
}

export function parsePlayChatGameInput(input: unknown): PlayChatGameInput | null {
  if (typeof input !== "object" || input === null) return null;
  const i = input as Record<string, unknown>;
  if (!isSegment(i.baseId)) return null;
  if (typeof i.requestId !== "string" || !UUID_V4.test(i.requestId)) return null;
  const request = normalizeGameRequest(i.request);
  if (request === null) return null;
  return { baseId: i.baseId, requestId: i.requestId, request };
}
