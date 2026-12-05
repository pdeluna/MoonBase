import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';

class DeleteMessageParams {
  const DeleteMessageParams({
    required this.baseId,
    required this.messageId,
  });

  final BaseId baseId;
  final MessageId messageId;
}

/// Deletes a chat message document. Authorization lives in Firestore rules
/// (author of a non-game message, or base owner).
class DeleteMessage implements UseCase<void, DeleteMessageParams> {
  const DeleteMessage(this.repo);

  final ChatRepository repo;

  @override
  Future<Either<Failure, void>> call(DeleteMessageParams p) =>
      repo.deleteMessage(baseId: p.baseId, messageId: p.messageId);
}
