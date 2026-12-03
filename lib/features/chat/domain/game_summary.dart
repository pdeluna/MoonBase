import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';

/// Human-readable fallback written into `Message.content` / `text`.
///
/// Shown only by app builds that predate chat games, or for an unknown
/// game kind. **Never parse this to recover a result.** The server writes
/// the same format in `functions/src/chatGames/summary.ts` (Part 2); a
/// mismatch there is cosmetic only.
String gameFallbackText(ChatGame game) {
  final body = switch (game) {
    CoinFlipGame(:final face) =>
      '🪙 Flipped a coin: ${face == CoinFace.heads ? 'Heads' : 'Tails'}',
    DiceRollGame(:final count, :final sides, :final rolls, :final total) =>
      count == 1
          ? '🎲 Rolled 1d$sides: $total'
          : '🎲 Rolled ${count}d$sides: ${rolls.join(' + ')} = $total',
    PickGame(:final choice, :final options) =>
      '🎯 Picked $choice from ${options.length} options',
  };
  final withPrompt = game.prompt == null ? body : '${game.prompt} — $body';
  return game.isOffline ? '$withPrompt (offline)' : withPrompt;
}
