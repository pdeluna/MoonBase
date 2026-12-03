import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_limits.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_readout.dart';

void main() {
  group('gameReadout', () {
    test('heads coin', () {
      const game = CoinFlipGame(
        source: GameSource.server,
        face: CoinFace.heads,
      );
      final readout = gameReadout(game);
      expect(readout.headline, 'Heads');
      expect(readout.detail, 'Coin flip');
    });

    test('dice [3, 5] d6', () {
      const game = DiceRollGame(
        source: GameSource.server,
        sides: 6,
        rolls: [3, 5],
      );
      final readout = gameReadout(game);
      expect(readout.headline, '8');
      expect(readout.detail, '3 + 5 on 2d6');
    });

    test('single die [17] d20', () {
      const game = DiceRollGame(
        source: GameSource.server,
        sides: 20,
        rolls: [17],
      );
      final readout = gameReadout(game);
      expect(readout.headline, '17');
      expect(readout.detail, 'd20');
    });

    test('pick Tacos of 3', () {
      const game = PickGame(
        source: GameSource.server,
        options: ['Tacos', 'Pizza', 'Sushi'],
        index: 0,
      );
      final readout = gameReadout(game);
      expect(readout.headline, 'Tacos');
      expect(readout.detail, 'from 3 options');
    });
  });

  group('requestFromGame', () {
    test('keeps coin settings and prompt; normalize passes', () {
      const game = CoinFlipGame(
        source: GameSource.local,
        face: CoinFace.tails,
        prompt: 'Who?',
      );
      final request = requestFromGame(game);
      expect(request, isA<CoinFlipRequest>());
      expect(request.prompt, 'Who?');
      expect(normalizeGameRequest(request).isRight, isTrue);
    });

    test('keeps dice settings and prompt; normalize passes', () {
      const game = DiceRollGame(
        source: GameSource.server,
        sides: 20,
        rolls: [4, 7, 2],
        prompt: 'Roll?',
      );
      final request = requestFromGame(game);
      expect(request, isA<DiceRollRequest>());
      final dice = request as DiceRollRequest;
      expect(dice.count, 3);
      expect(dice.sides, 20);
      expect(dice.prompt, 'Roll?');
      expect(normalizeGameRequest(request).isRight, isTrue);
    });

    test('keeps pick settings and prompt; normalize passes', () {
      const game = PickGame(
        source: GameSource.server,
        options: ['A', 'B'],
        index: 1,
        prompt: 'Dinner?',
      );
      final request = requestFromGame(game);
      expect(request, isA<PickRequest>());
      final pick = request as PickRequest;
      expect(pick.options, ['A', 'B']);
      expect(pick.prompt, 'Dinner?');
      expect(normalizeGameRequest(request).isRight, isTrue);
    });
  });
}
