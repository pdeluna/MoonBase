import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_summary.dart';

void main() {
  group('gameFallbackText', () {
    test('server coin heads, no prompt', () {
      const game = CoinFlipGame(
        source: GameSource.server,
        face: CoinFace.heads,
      );
      expect(gameFallbackText(game), '🪙 Flipped a coin: Heads');
    });

    test('server dice [3, 5] d6', () {
      const game = DiceRollGame(
        source: GameSource.server,
        sides: 6,
        rolls: [3, 5],
      );
      expect(gameFallbackText(game), '🎲 Rolled 2d6: 3 + 5 = 8');
    });

    test('server single die [17] d20', () {
      const game = DiceRollGame(
        source: GameSource.server,
        sides: 20,
        rolls: [17],
      );
      expect(gameFallbackText(game), '🎲 Rolled 1d20: 17');
    });

    test("local pick 'Tacos' of 3 with prompt Dinner?", () {
      final game = PickGame(
        source: GameSource.local,
        prompt: 'Dinner?',
        playedAt: DateTime.utc(2026, 3, 15),
        options: const ['Tacos', 'Pizza', 'Sushi'],
        index: 0,
      );
      expect(
        gameFallbackText(game),
        'Dinner? — 🎯 Picked Tacos from 3 options (offline)',
      );
    });
  });
}
