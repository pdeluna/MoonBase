import type { StoredGame } from "./roll";

// Fallback `text` for app builds that predate chat games. The app never
// parses it. Same format as gameFallbackText in
// lib/features/chat/domain/game_summary.dart, minus the "(offline)" suffix,
// because server results are never offline.
function bodyText(game: StoredGame): string {
  switch (game.kind) {
    case "coin":
      return `🪙 Flipped a coin: ${game.result.face === "heads" ? "Heads" : "Tails"}`;
    case "dice": {
      const { count, sides } = game.input;
      const { rolls, total } = game.result;
      return count === 1
        ? `🎲 Rolled 1d${sides}: ${total}`
        : `🎲 Rolled ${count}d${sides}: ${rolls.join(" + ")} = ${total}`;
    }
    case "pick":
      return `🎯 Picked ${game.result.choice} from ${game.input.options.length} options`;
  }
}

export function fallbackText(game: StoredGame): string {
  const body = bodyText(game);
  return game.prompt === undefined ? body : `${game.prompt} — ${body}`;
}
