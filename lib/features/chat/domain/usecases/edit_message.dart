import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/core/validators.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';

class EditMessageParams {
  const EditMessageParams({
    required this.baseId,
    required this.messageId,
    required this.text,
    required this.hasMedia,
  });

  final BaseId baseId;
  final MessageId messageId;
  final String text;

  /// Whether the existing message already has media. Empty text is allowed
  /// only when this is true (media is never changed by an edit).
  final bool hasMedia;
}

/// Validates an edit payload then forwards to the repository.
///
/// Rules mirrored here and in `firestore.rules`:
/// - trimmed text length ≤ [kMessageMaxLen]
/// - non-empty text, or empty text only when [EditMessageParams.hasMedia]
class EditMessage implements UseCase<void, EditMessageParams> {
  const EditMessage(this.repo);

  final ChatRepository repo;

  @override
  Future<Either<Failure, void>> call(EditMessageParams p) async {
    final text = p.text.trim();
    if (text.length > kMessageMaxLen) {
      return const Left(ValidationFailure('That message is too long.'));
    }
    if (text.isEmpty && !p.hasMedia) {
      return const Left(ValidationFailure(
        'Write something or keep a photo or video on the message.',
      ));
    }
    return repo.editMessage(
      baseId: p.baseId,
      messageId: p.messageId,
      text: text,
    );
  }
}
