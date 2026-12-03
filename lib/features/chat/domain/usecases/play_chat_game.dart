import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_limits.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_roller.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_game_repository.dart';

class PlayChatGameParams {
  const PlayChatGameParams({
    required this.baseId,
    required this.requestId,
    required this.request,
    required this.isOffline,
  });

  final BaseId baseId;

  /// Minted once per tap; reused on every retry of that tap.
  final MessageId requestId;

  final GameRequest request;

  /// True when the chat feed is serving from cache (`ChatFreshness.cached`).
  /// Decided before anything is sent; never flipped after a server attempt.
  final bool isOffline;
}

sealed class GameOutcome {
  const GameOutcome();
}

/// Online: the server accepted the request and wrote message [messageId].
/// The result arrives through the message stream.
final class ServerGameRequested extends GameOutcome {
  const ServerGameRequested(this.messageId);
  final MessageId messageId;
}

/// Offline: rolled on this phone. The caller sends [game] as a message
/// through the outbox, using the same request id as the message id.
final class LocalGameRolled extends GameOutcome {
  const LocalGameRolled(this.game);
  final ChatGame game;
}

/// Validates the request, then rolls locally (offline) or asks the server
/// (online). The online/offline choice is made by the caller before this
/// runs and is never changed after a server attempt: a timed-out request
/// may already have produced a result, and a local fallback would post a
/// second one.
class PlayChatGame implements UseCase<GameOutcome, PlayChatGameParams> {
  PlayChatGame(
    this._repo, {
    GameRoller? roller,
    DateTime Function()? now,
  })  : _roller = roller ?? GameRoller(),
        _now = now ?? (() => DateTime.now().toUtc());

  final ChatGameRepository _repo;
  final GameRoller _roller;
  final DateTime Function() _now;

  @override
  Future<Either<Failure, GameOutcome>> call(PlayChatGameParams p) async {
    final normalized = normalizeGameRequest(p.request);
    final failure = normalized.match<Failure?>((f) => f, (_) => null);
    if (failure != null) return Left(failure);
    final request = normalized.getOrElse(
      () => throw StateError('normalizeGameRequest returned neither side'),
    );

    if (p.isOffline) {
      return Right(LocalGameRolled(_roller.roll(request, playedAt: _now())));
    }

    final result = await _repo.playOnServer(
      baseId: p.baseId,
      requestId: p.requestId,
      request: request,
    );
    return result.map<GameOutcome>(ServerGameRequested.new);
  }
}
