import 'package:cloud_functions/cloud_functions.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_game_remote_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/models/game_request_codec.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_game_repository.dart';

/// Online chat games over the `playChatGame` callable.
///
/// `invalid-argument` and `already-exists` get game-specific copy before
/// [mapException]. Every other functions code takes the shared Firebase
/// mapping (`permission-denied` → [PermissionDeniedFailure], `unavailable` /
/// `deadline-exceeded` → [NetworkFailure]); a hang becomes
/// [NetworkTimeoutFailure] through [guardWithTimeout].
class ChatGameRepositoryImpl implements ChatGameRepository {
  ChatGameRepositoryImpl({required this.remote});

  final ChatGameRemoteDataSource remote;

  @override
  Future<Either<Failure, MessageId>> playOnServer({
    required BaseId baseId,
    required MessageId requestId,
    required GameRequest request,
  }) {
    return guardWithTimeout(() async {
      try {
        final id = await remote.playChatGame(
          baseId: baseId.value,
          requestId: requestId.value,
          request: gameRequestToWire(request),
        );
        return MessageId(id);
      } on FirebaseFunctionsException catch (error) {
        final mapped = _chatGameFailure(error);
        if (mapped != null) throw mapped;
        rethrow;
      }
    });
  }
}

Failure? _chatGameFailure(FirebaseFunctionsException error) {
  return switch (error.code) {
    'invalid-argument' => const ValidationFailure(
        "That game couldn't be played. Check the options and try again.",
      ),
    'already-exists' => const ValidationFailure(
        'Something went wrong starting that game. Please try again.',
      ),
    _ => null,
  };
}
