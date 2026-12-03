import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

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
  final cases = jsonDecode(
    File('fixtures/chat_game_cases.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  List<Map<String, dynamic>> casesIn(String key) =>
      (cases[key] as List).cast<Map<String, dynamic>>();

  group('valid cases normalize to Right', () {
    for (final c in casesIn('valid')) {
      test(c['name'] as String, () {
        final request = _fromWire(c['request'] as Map<String, dynamic>);
        expect(request, isNotNull);
        expect(normalizeGameRequest(request!).isRight, isTrue);
      });
    }
  });

  group('invalid cases normalize to Left', () {
    for (final c in casesIn('invalid')) {
      if (c['wireOnly'] == true) {
        continue; // e.g. unknown kind: server/rules only
      }
      test(c['name'] as String, () {
        final request = _fromWire(c['request'] as Map<String, dynamic>);
        expect(request, isNotNull);
        expect(normalizeGameRequest(request!).isLeft, isTrue);
      });
    }
  });
}
