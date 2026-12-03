/// What the player asked for, before any result exists.
///
/// Built by the Toybox panels (and later, maybe, slash commands).
/// Validated and normalized by [normalizeGameRequest] before it is rolled.
sealed class GameRequest {
  const GameRequest({this.prompt});

  /// Optional question. May be untrimmed until normalized.
  final String? prompt;
}

final class CoinFlipRequest extends GameRequest {
  const CoinFlipRequest({super.prompt});
}

final class DiceRollRequest extends GameRequest {
  const DiceRollRequest({
    required this.count,
    required this.sides,
    super.prompt,
  });

  final int count;
  final int sides;
}

final class PickRequest extends GameRequest {
  const PickRequest({required this.options, super.prompt});

  /// May be untrimmed until normalized.
  final List<String> options;
}
