import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_limits.dart';

void main() {
  group('normalizeGameRequest', () {
    test('a prompt of only spaces normalizes to null', () {
      final result = normalizeGameRequest(const CoinFlipRequest(prompt: '   '));

      expect(result, isA<Right<Failure, GameRequest>>());
      final request = (result as Right<Failure, GameRequest>).value;
      expect(request.prompt, isNull);
    });

    test("padded pick options normalize to ['Tacos', 'Pizza']", () {
      final result = normalizeGameRequest(
        const PickRequest(options: ['  Tacos ', 'Pizza']),
      );

      expect(result, isA<Right<Failure, GameRequest>>());
      final request =
          (result as Right<Failure, GameRequest>).value as PickRequest;
      expect(request.options, ['Tacos', 'Pizza']);
    });

    test(
        "case-insensitive duplicates return Left('Each option must be different.')",
        () {
      final result = normalizeGameRequest(
        const PickRequest(options: ['Tacos', 'tacos']),
      );

      expect(result, isA<Left<Failure, GameRequest>>());
      final failure = (result as Left<Failure, GameRequest>).value;
      expect(failure, isA<ValidationFailure>());
      expect(failure.message, 'Each option must be different.');
    });

    test('dice request trims prompt to Dishes?', () {
      final result = normalizeGameRequest(
        const DiceRollRequest(count: 2, sides: 6, prompt: '  Dishes? '),
      );

      expect(result, isA<Right<Failure, GameRequest>>());
      final request =
          (result as Right<Failure, GameRequest>).value as DiceRollRequest;
      expect(request.prompt, 'Dishes?');
      expect(request.count, 2);
      expect(request.sides, 6);
    });
  });
}
