import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';

/// Encodes and decodes `Message.game`.
///
/// Two shapes differ only in how `playedAt` is stored:
/// - Firestore (`toFirestore` / `fromFirestore`): `Timestamp`.
/// - Outbox rows (`toMap` / `fromMap`, SharedPreferences JSON): ISO-8601 string.
///
/// Decoding is forgiving: an unknown `kind`, an unknown `source`, or any
/// inconsistent field returns `null`, and the message renders its `text`
/// fallback. Decoding never throws.
abstract final class GameCodec {
  static ChatGame? fromFirestore(Object? raw) => _decode(
        raw,
        readPlayedAt: (v) => v is Timestamp ? v.toDate().toUtc() : null,
      );

  static ChatGame? fromMap(Object? raw) => _decode(
        raw,
        readPlayedAt: (v) => v is String ? DateTime.tryParse(v)?.toUtc() : null,
      );

  static Map<String, Object?> toFirestore(ChatGame game) => _encode(
        game,
        writePlayedAt: (d) => Timestamp.fromDate(d.toUtc()),
      );

  static Map<String, Object?> toMap(ChatGame game) => _encode(
        game,
        writePlayedAt: (d) => d.toUtc().toIso8601String(),
      );

  static Map<String, Object?> _encode(
    ChatGame game, {
    required Object Function(DateTime) writePlayedAt,
  }) {
    final (
      String kind,
      Map<String, Object?> input,
      Map<String, Object?> result
    ) = switch (game) {
      CoinFlipGame(:final face) => (
          'coin',
          <String, Object?>{},
          <String, Object?>{'face': face.name},
        ),
      DiceRollGame(:final count, :final sides, :final rolls, :final total) => (
          'dice',
          <String, Object?>{'count': count, 'sides': sides},
          <String, Object?>{'rolls': List<int>.of(rolls), 'total': total},
        ),
      PickGame(:final options, :final index, :final choice) => (
          'pick',
          <String, Object?>{'options': List<String>.of(options)},
          <String, Object?>{'index': index, 'choice': choice},
        ),
    };
    final playedAt = game.playedAt;
    return <String, Object?>{
      'kind': kind,
      'source': game.source.name,
      if (game.prompt != null) 'prompt': game.prompt,
      if (playedAt != null) 'playedAt': writePlayedAt(playedAt),
      'input': input,
      'result': result,
    };
  }

  static ChatGame? _decode(
    Object? raw, {
    required DateTime? Function(Object?) readPlayedAt,
  }) {
    if (raw is! Map) return null;
    final source = switch (raw['source']) {
      'server' => GameSource.server,
      'local' => GameSource.local,
      _ => null,
    };
    final input = raw['input'];
    final result = raw['result'];
    if (source == null || input is! Map || result is! Map) return null;

    final rawPrompt = raw['prompt'];
    final prompt =
        rawPrompt is String && rawPrompt.isNotEmpty ? rawPrompt : null;
    final playedAt = readPlayedAt(raw['playedAt']);

    switch (raw['kind']) {
      case 'coin':
        final face = switch (result['face']) {
          'heads' => CoinFace.heads,
          'tails' => CoinFace.tails,
          _ => null,
        };
        if (face == null) return null;
        return CoinFlipGame(
          source: source,
          prompt: prompt,
          playedAt: playedAt,
          face: face,
        );

      case 'dice':
        final sides = input['sides'];
        final count = input['count'];
        final rolls = result['rolls'];
        if (sides is! int || count is! int || rolls is! List) return null;
        if (rolls.length != count || rolls.any((r) => r is! int)) return null;
        return DiceRollGame(
          source: source,
          prompt: prompt,
          playedAt: playedAt,
          sides: sides,
          rolls: List<int>.unmodifiable(rolls.cast<int>()),
        );

      case 'pick':
        final options = input['options'];
        final index = result['index'];
        if (options is! List || options.any((o) => o is! String)) return null;
        if (index is! int || index < 0 || index >= options.length) return null;
        return PickGame(
          source: source,
          prompt: prompt,
          playedAt: playedAt,
          options: List<String>.unmodifiable(options.cast<String>()),
          index: index,
        );

      default:
        return null;
    }
  }
}
