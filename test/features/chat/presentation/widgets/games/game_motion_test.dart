import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_motion.dart';

void main() {
  group('stableHash', () {
    test('FNV-1a reference for "a"', () {
      expect(stableHash('a'), 0xe40c292c);
    });

    test('same input always yields the same output', () {
      expect(stableHash('msg-42'), stableHash('msg-42'));
      expect(stableHash('Dinner?'), isNot(stableHash('Dinner!')));
    });
  });

  group('wheelStopAngle / wedgeUnderPointer', () {
    test('lands on the chosen index for every count, index and 20 seeds', () {
      for (var n = 2; n <= 12; n++) {
        for (var index = 0; index < n; index++) {
          for (var i = 0; i < 20; i++) {
            final seed = 'msg-$i';
            final rotation = wheelStopAngle(
              optionCount: n,
              index: index,
              seed: seed,
            );
            expect(
              wedgeUnderPointer(optionCount: n, rotation: rotation),
              index,
              reason: 'n=$n index=$index seed=$seed',
            );
          }
        }
      }
    });

    test('default 5 turns spins more than 4 full turns', () {
      final rotation = wheelStopAngle(
        optionCount: 3,
        index: 1,
        seed: 'msg-0',
      );
      expect(rotation, greaterThan(4 * 2 * pi));
    });
  });

  group('coinHalfTurns / showsHeads', () {
    test('heads is even half-turns; tails is odd; showsHeads matches', () {
      final headsTurns = coinHalfTurns(CoinFace.heads);
      final tailsTurns = coinHalfTurns(CoinFace.tails);
      expect(headsTurns.isEven, isTrue);
      expect(tailsTurns.isOdd, isTrue);
      expect(showsHeads(headsTurns * pi), isTrue);
      expect(showsHeads(tailsTurns * pi), isFalse);
    });
  });
}
