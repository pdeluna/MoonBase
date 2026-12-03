import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_roller.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_game_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/play_chat_game.dart';

class _MockGameRepo extends Mock implements ChatGameRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(const CoinFlipRequest());
    registerFallbackValue(const BaseId('fallback-base'));
    registerFallbackValue(const MessageId('fallback-msg'));
  });

  late _MockGameRepo repo;
  late DateTime now;
  late PlayChatGame useCase;

  setUp(() {
    repo = _MockGameRepo();
    now = DateTime.utc(2026, 3, 15, 12);
    useCase = PlayChatGame(
      repo,
      roller: GameRoller(),
      now: () => now,
    );
  });

  PlayChatGameParams params({
    required GameRequest request,
    required bool isOffline,
    MessageId requestId = const MessageId('req-1'),
  }) =>
      PlayChatGameParams(
        baseId: const BaseId('b1'),
        requestId: requestId,
        request: request,
        isOffline: isOffline,
      );

  group('PlayChatGame', () {
    test('offline dice → LocalGameRolled; playOnServer never called', () async {
      final result = await useCase(params(
        request: const DiceRollRequest(count: 2, sides: 6),
        isOffline: true,
      ));

      expect(result, isA<Right<Failure, GameOutcome>>());
      final outcome = (result as Right<Failure, GameOutcome>).value;
      expect(outcome, isA<LocalGameRolled>());
      final game = (outcome as LocalGameRolled).game as DiceRollGame;
      expect(game.source, GameSource.local);
      expect(game.playedAt, now);
      expect(game.count, 2);
      expect(game.sides, 6);
      verifyNever(() => repo.playOnServer(
            baseId: any(named: 'baseId'),
            requestId: any(named: 'requestId'),
            request: any(named: 'request'),
          ));
    });

    test('online → ServerGameRequested; request is normalized', () async {
      when(() => repo.playOnServer(
            baseId: any(named: 'baseId'),
            requestId: any(named: 'requestId'),
            request: any(named: 'request'),
          )).thenAnswer((_) async => const Right(MessageId('req-1')));

      final result = await useCase(params(
        request: const PickRequest(options: ['  Tacos ', 'Pizza']),
        isOffline: false,
      ));

      expect(result, isA<Right<Failure, GameOutcome>>());
      final outcome = (result as Right<Failure, GameOutcome>).value;
      expect(outcome, isA<ServerGameRequested>());
      expect(
          (outcome as ServerGameRequested).messageId, const MessageId('req-1'));

      final captured = verify(() => repo.playOnServer(
            baseId: const BaseId('b1'),
            requestId: const MessageId('req-1'),
            request: captureAny(named: 'request'),
          )).captured.single as PickRequest;
      expect(captured.options, ['Tacos', 'Pizza']);
    });

    test('invalid request → Left(ValidationFailure); repo never called',
        () async {
      for (final offline in [true, false]) {
        final result = await useCase(params(
          request: const DiceRollRequest(count: 0, sides: 6),
          isOffline: offline,
        ));

        expect(result, isA<Left<Failure, GameOutcome>>());
        final failure = (result as Left<Failure, GameOutcome>).value;
        expect(failure, isA<ValidationFailure>());
      }

      verifyNever(() => repo.playOnServer(
            baseId: any(named: 'baseId'),
            requestId: any(named: 'requestId'),
            request: any(named: 'request'),
          ));
    });

    test('server failure passes through as Left', () async {
      when(() => repo.playOnServer(
            baseId: any(named: 'baseId'),
            requestId: any(named: 'requestId'),
            request: any(named: 'request'),
          )).thenAnswer((_) async => const Left(NetworkTimeoutFailure()));

      final result = await useCase(params(
        request: const CoinFlipRequest(),
        isOffline: false,
      ));

      expect(result, isA<Left<Failure, GameOutcome>>());
      expect(
        (result as Left<Failure, GameOutcome>).value,
        isA<NetworkTimeoutFailure>(),
      );
    });
  });
}
