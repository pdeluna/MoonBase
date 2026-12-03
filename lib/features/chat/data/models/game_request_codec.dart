import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';

/// The `request` field of the `playChatGame` callable's input. Same shape as
/// `fixtures/chat_game_cases.json`, which the server parses with
/// `normalizeGameRequest` in `functions/src/chatGames/input.ts`.
Map<String, Object?> gameRequestToWire(GameRequest request) =>
    <String, Object?>{
      ...switch (request) {
        CoinFlipRequest() => <String, Object?>{'kind': 'coin'},
        DiceRollRequest(:final count, :final sides) => <String, Object?>{
            'kind': 'dice',
            'count': count,
            'sides': sides,
          },
        PickRequest(:final options) => <String, Object?>{
            'kind': 'pick',
            'options': List<String>.of(options),
          },
      },
      if (request.prompt != null) 'prompt': request.prompt,
    };
