/// A chance game played in a base chat, as stored on a message.
///
/// A [ChatGame] always holds a final result. It was rolled by the
/// `playChatGame` callable ([GameSource.server]) or by [GameRoller] while
/// offline ([GameSource.local]). Nothing in the app re-rolls a game or reads
/// a result back out of `Message.content`.
library;

enum GameSource {
  /// Rolled by the `playChatGame` callable. Clients cannot write this.
  server,

  /// Rolled on the phone while offline. Shown with an "Offline" label.
  local,
}

enum CoinFace { heads, tails }

sealed class ChatGame {
  const ChatGame({required this.source, this.prompt, this.playedAt});

  final GameSource source;

  /// Optional question ("Who does the dishes?"), already trimmed.
  /// Null when there is none.
  final String? prompt;

  /// The phone's clock at the roll. Set for [GameSource.local] only.
  /// Display-only: chat order follows the message's server `createdAt`.
  final DateTime? playedAt;

  bool get isOffline => source == GameSource.local;
}

final class CoinFlipGame extends ChatGame {
  const CoinFlipGame({
    required super.source,
    required this.face,
    super.prompt,
    super.playedAt,
  });

  final CoinFace face;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CoinFlipGame &&
          other.source == source &&
          other.prompt == prompt &&
          other.playedAt == playedAt &&
          other.face == face);

  @override
  int get hashCode => Object.hash(source, prompt, playedAt, face);

  @override
  String toString() => 'CoinFlipGame(${face.name}, ${source.name})';
}

final class DiceRollGame extends ChatGame {
  const DiceRollGame({
    required super.source,
    required this.sides,
    required this.rolls,
    super.prompt,
    super.playedAt,
  });

  final int sides;

  /// One entry per die, each in 1..[sides].
  final List<int> rolls;

  int get count => rolls.length;

  int get total => rolls.fold(0, (sum, r) => sum + r);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DiceRollGame &&
          other.source == source &&
          other.prompt == prompt &&
          other.playedAt == playedAt &&
          other.sides == sides &&
          _listEquals(other.rolls, rolls));

  @override
  int get hashCode =>
      Object.hash(source, prompt, playedAt, sides, Object.hashAll(rolls));

  @override
  String toString() => 'DiceRollGame(${count}d$sides: $rolls, ${source.name})';
}

final class PickGame extends ChatGame {
  const PickGame({
    required super.source,
    required this.options,
    required this.index,
    super.prompt,
    super.playedAt,
  });

  /// Trimmed options, in the order the player entered them.
  final List<String> options;

  /// Index of the chosen option in [options].
  final int index;

  String get choice => options[index];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PickGame &&
          other.source == source &&
          other.prompt == prompt &&
          other.playedAt == playedAt &&
          other.index == index &&
          _listEquals(other.options, options));

  @override
  int get hashCode =>
      Object.hash(source, prompt, playedAt, index, Object.hashAll(options));

  @override
  String toString() => 'PickGame($choice of ${options.length}, ${source.name})';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
