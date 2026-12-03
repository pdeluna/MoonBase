import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_roller.dart';

class _ScriptedRandom implements Random {
  _ScriptedRandom({this.ints = const [], this.boolValue = true});

  final List<int> ints;
  final bool boolValue;
  var _next = 0;

  @override
  int nextInt(int max) {
    final v = ints[_next++];
    if (v < 0 || v >= max) {
      throw StateError('scripted $v is out of range for nextInt($max)');
    }
    return v;
  }

  @override
  bool nextBool() => boolValue;

  @override
  double nextDouble() => throw UnimplementedError();
}

void main() {
  final playedAt = DateTime.utc(2026, 3, 15, 12);

  group('GameRoller', () {
    test('coin with boolValue true → heads; source local; playedAt set', () {
      final roller = GameRoller(random: _ScriptedRandom(boolValue: true));
      final game = roller.roll(
        const CoinFlipRequest(),
        playedAt: playedAt,
      ) as CoinFlipGame;

      expect(game.face, CoinFace.heads);
      expect(game.source, GameSource.local);
      expect(game.playedAt, playedAt);
    });

    test('coin with boolValue false → tails', () {
      final roller = GameRoller(random: _ScriptedRandom(boolValue: false));
      final game = roller.roll(
        const CoinFlipRequest(),
        playedAt: playedAt,
      ) as CoinFlipGame;

      expect(game.face, CoinFace.tails);
      expect(game.source, GameSource.local);
      expect(game.playedAt, playedAt);
    });

    test('2d6 with ints [2, 4] → rolls [3, 5], total 8', () {
      final roller = GameRoller(random: _ScriptedRandom(ints: [2, 4]));
      final game = roller.roll(
        const DiceRollRequest(count: 2, sides: 6),
        playedAt: playedAt,
      ) as DiceRollGame;

      expect(game.rolls, [3, 5]);
      expect(game.total, 8);
      expect(game.count, 2);
      expect(game.sides, 6);
      expect(game.source, GameSource.local);
    });

    test("pick with ints [1] → index 1, choice 'B'", () {
      final roller = GameRoller(random: _ScriptedRandom(ints: [1]));
      final game = roller.roll(
        const PickRequest(options: ['A', 'B', 'C']),
        playedAt: playedAt,
      ) as PickGame;

      expect(game.index, 1);
      expect(game.choice, 'B');
      expect(game.source, GameSource.local);
    });

    test('Random.secure 1d20 stays in 1..20 over 500 rolls', () {
      final roller = GameRoller();
      for (var i = 0; i < 500; i++) {
        final game = roller.roll(
          const DiceRollRequest(count: 1, sides: 20),
          playedAt: playedAt,
        ) as DiceRollGame;
        expect(game.rolls.single, inInclusiveRange(1, 20));
      }
    });

    test('Random.secure pick from 3 stays in 0..2 over 500 rolls', () {
      final roller = GameRoller();
      const options = ['A', 'B', 'C'];
      for (var i = 0; i < 500; i++) {
        final game = roller.roll(
          const PickRequest(options: options),
          playedAt: playedAt,
        ) as PickGame;
        expect(game.index, inInclusiveRange(0, 2));
      }
    });
  });
}
