import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/data/models/game_codec.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';

void main() {
  final playedAt = DateTime.utc(2026, 3, 15, 12, 30);

  final localCoin = CoinFlipGame(
    source: GameSource.local,
    prompt: 'Who?',
    playedAt: playedAt,
    face: CoinFace.heads,
  );
  final localDice = DiceRollGame(
    source: GameSource.local,
    prompt: 'Roll?',
    playedAt: playedAt,
    sides: 6,
    rolls: const [3, 5],
  );
  final localPick = PickGame(
    source: GameSource.local,
    prompt: 'Dinner?',
    playedAt: playedAt,
    options: const ['Tacos', 'Pizza'],
    index: 0,
  );

  group('GameCodec round-trips', () {
    for (final game in <ChatGame>[localCoin, localDice, localPick]) {
      test('toMap/fromMap keeps ${game.runtimeType}', () {
        expect(GameCodec.fromMap(GameCodec.toMap(game)), game);
      });

      test('toFirestore/fromFirestore keeps ${game.runtimeType}', () {
        expect(GameCodec.fromFirestore(GameCodec.toFirestore(game)), game);
      });
    }
  });

  test('toFirestore writes Timestamp playedAt; toMap writes ISO string', () {
    final firestore = GameCodec.toFirestore(localDice);
    final map = GameCodec.toMap(localDice);
    expect(firestore['playedAt'], isA<Timestamp>());
    expect(
      (firestore['playedAt'] as Timestamp).toDate().toUtc(),
      playedAt,
    );
    expect(map['playedAt'], playedAt.toIso8601String());
  });

  test('server-shaped 2d6 Firestore map decodes', () {
    final game = GameCodec.fromFirestore({
      'kind': 'dice',
      'source': 'server',
      'input': {'count': 2, 'sides': 6},
      'result': {
        'rolls': [3, 5],
        'total': 8,
      },
    });
    expect(
      game,
      const DiceRollGame(
        source: GameSource.server,
        sides: 6,
        rolls: [3, 5],
      ),
    );
  });

  group('forgiving decode → null', () {
    test('unknown kind', () {
      expect(
        GameCodec.fromMap({
          'kind': 'spinner',
          'source': 'local',
          'input': <String, Object?>{},
          'result': <String, Object?>{},
        }),
        isNull,
      );
    });

    test('unknown source', () {
      expect(
        GameCodec.fromMap({
          'kind': 'coin',
          'source': 'robot',
          'input': <String, Object?>{},
          'result': {'face': 'heads'},
        }),
        isNull,
      );
    });

    test('dice rolls length mismatch', () {
      expect(
        GameCodec.fromMap({
          'kind': 'dice',
          'source': 'local',
          'input': {'count': 2, 'sides': 6},
          'result': {
            'rolls': [1],
            'total': 1,
          },
        }),
        isNull,
      );
    });

    test('pick index out of range', () {
      expect(
        GameCodec.fromMap({
          'kind': 'pick',
          'source': 'local',
          'input': {
            'options': ['A', 'B'],
          },
          'result': {'index': 2, 'choice': 'A'},
        }),
        isNull,
      );
    });

    test('raw String', () {
      expect(GameCodec.fromMap('not a map'), isNull);
    });

    test('null', () {
      expect(GameCodec.fromMap(null), isNull);
    });
  });

  test('toFirestore omits prompt and playedAt when both are null', () {
    const game = CoinFlipGame(
      source: GameSource.server,
      face: CoinFace.tails,
    );
    final encoded = GameCodec.toFirestore(game);
    expect(encoded.containsKey('prompt'), isFalse);
    expect(encoded.containsKey('playedAt'), isFalse);
    expect(encoded['kind'], 'coin');
    expect(encoded['source'], 'server');
  });
}
