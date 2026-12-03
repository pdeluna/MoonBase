import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';

/// Chat-game limits.
///
/// MIRRORED in `functions/src/chatGames/limits.ts` and the chat-games block
/// of `firestore.rules`. Change all three together; the shared cases in
/// `fixtures/chat_game_cases.json` catch drift.
abstract final class GameLimits {
  static const int maxPromptLength = 100;
  static const int minDice = 1;
  static const int maxDice = 10;
  static const List<int> allowedSides = [4, 6, 8, 10, 12, 20];
  static const int minOptions = 2;
  static const int maxOptions = 12;
  static const int maxOptionLength = 50;
}

/// Validates [request] and returns a normalized copy: prompt and options
/// trimmed, blank prompt → null, options list unmodifiable.
///
/// Returns `Left(ValidationFailure)` with user-facing copy on the first
/// rule broken. The UI should make most of these impossible; this is the
/// backstop, and the server and rules check again.
Either<Failure, GameRequest> normalizeGameRequest(GameRequest request) {
  final trimmedPrompt = request.prompt?.trim();
  final prompt =
      (trimmedPrompt == null || trimmedPrompt.isEmpty) ? null : trimmedPrompt;
  if (prompt != null && prompt.length > GameLimits.maxPromptLength) {
    return const Left(ValidationFailure(
      'Keep the question to ${GameLimits.maxPromptLength} characters or fewer.',
    ));
  }

  switch (request) {
    case CoinFlipRequest():
      return Right(CoinFlipRequest(prompt: prompt));

    case DiceRollRequest(:final count, :final sides):
      if (count < GameLimits.minDice || count > GameLimits.maxDice) {
        return const Left(ValidationFailure(
          'Roll between ${GameLimits.minDice} and ${GameLimits.maxDice} dice.',
        ));
      }
      if (!GameLimits.allowedSides.contains(sides)) {
        return const Left(ValidationFailure(
          'Pick a d4, d6, d8, d10, d12 or d20.',
        ));
      }
      return Right(DiceRollRequest(count: count, sides: sides, prompt: prompt));

    case PickRequest(:final options):
      final trimmed = [for (final o in options) o.trim()];
      if (trimmed.length < GameLimits.minOptions ||
          trimmed.length > GameLimits.maxOptions) {
        return const Left(ValidationFailure(
          'Add between ${GameLimits.minOptions} and '
          '${GameLimits.maxOptions} options.',
        ));
      }
      if (trimmed.any((o) => o.isEmpty)) {
        return const Left(ValidationFailure("Options can't be blank."));
      }
      if (trimmed.any((o) => o.length > GameLimits.maxOptionLength)) {
        return const Left(ValidationFailure(
          'Keep each option to ${GameLimits.maxOptionLength} characters '
          'or fewer.',
        ));
      }
      final seen = <String>{};
      for (final o in trimmed) {
        if (!seen.add(o.toLowerCase())) {
          return const Left(
              ValidationFailure('Each option must be different.'));
        }
      }
      return Right(PickRequest(
        options: List.unmodifiable(trimmed),
        prompt: prompt,
      ));
  }
}
