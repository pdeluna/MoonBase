import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/data/models/game_request_codec.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_limits.dart';

GameRequest? _fromWire(Map<String, dynamic> w) {
  final prompt = w['prompt'] as String?;
  return switch (w['kind']) {
    'coin' => CoinFlipRequest(prompt: prompt),
    'dice' => DiceRollRequest(
        count: w['count'] as int,
        sides: w['sides'] as int,
        prompt: prompt,
      ),
    'pick' => PickRequest(
        options: (w['options'] as List).cast<String>(),
        prompt: prompt,
      ),
    _ => null,
  };
}

void main() {
  test('CoinFlipRequest encodes without prompt', () {
    expect(gameRequestToWire(const CoinFlipRequest()), {'kind': 'coin'});
  });

  test('DiceRollRequest encodes with prompt', () {
    expect(
      gameRequestToWire(
        const DiceRollRequest(count: 2, sides: 6, prompt: 'Dishes?'),
      ),
      {
        'kind': 'dice',
        'count': 2,
        'sides': 6,
        'prompt': 'Dishes?',
      },
    );
  });

  group('valid fixture cases encode and re-normalize', () {
    final cases = jsonDecode(
      File('fixtures/chat_game_cases.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final valid = (cases['valid'] as List).cast<Map<String, dynamic>>();

    for (final c in valid) {
      test(c['name'] as String, () {
        final raw = c['request'] as Map<String, dynamic>;
        final request = _fromWire(raw);
        expect(request, isNotNull);
        final normalized = normalizeGameRequest(request!);
        expect(normalized.isRight, isTrue);
        final wire = gameRequestToWire(
          normalized.getOrElse(
            () => throw StateError('expected Right'),
          ),
        );
        expect(wire['kind'], raw['kind']);
        final again = _fromWire(Map<String, dynamic>.from(wire));
        expect(again, isNotNull);
        expect(normalizeGameRequest(again!).isRight, isTrue);
      });
    }
  });
}
