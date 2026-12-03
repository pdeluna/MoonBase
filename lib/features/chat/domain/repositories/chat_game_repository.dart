import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';

/// Port for the online game path. Implemented in Part 3 over the
/// `playChatGame` callable.
///
/// The offline path does not use this port. It sends an ordinary message
/// (with `Message.game` set) through `ChatController` and the chat outbox.
abstract class ChatGameRepository {
  /// Asks the server to play [request] in [baseId]. The server rolls,
  /// creates `bases/{baseId}/messages/{requestId}`, and returns that id.
  ///
  /// Idempotent on [requestId]: a retry with the same id returns the first
  /// result's id and never rolls again. The result itself arrives through
  /// the normal message stream.
  Future<Either<Failure, MessageId>> playOnServer({
    required BaseId baseId,
    required MessageId requestId,
    required GameRequest request,
  });
}
