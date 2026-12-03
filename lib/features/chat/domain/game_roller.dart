import 'dart:math';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';

/// Rolls a game on the phone. Used only on the offline path; online
/// results come from the `playChatGame` callable.
///
/// [random] defaults to [Random.secure]. Tests inject a scripted [Random].
/// Expects a request already passed through `normalizeGameRequest`.
class GameRoller {
  GameRoller({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  ChatGame roll(GameRequest request, {required DateTime playedAt}) {
    return switch (request) {
      CoinFlipRequest(:final prompt) => CoinFlipGame(
          source: GameSource.local,
          prompt: prompt,
          playedAt: playedAt,
          face: _random.nextBool() ? CoinFace.heads : CoinFace.tails,
        ),
      DiceRollRequest(:final count, :final sides, :final prompt) =>
        DiceRollGame(
          source: GameSource.local,
          prompt: prompt,
          playedAt: playedAt,
          sides: sides,
          rolls: List.unmodifiable([
            for (var i = 0; i < count; i++) _random.nextInt(sides) + 1,
          ]),
        ),
      PickRequest(:final options, :final prompt) => PickGame(
          source: GameSource.local,
          prompt: prompt,
          playedAt: playedAt,
          options: List.unmodifiable(options),
          index: _random.nextInt(options.length),
        ),
    };
  }
}
