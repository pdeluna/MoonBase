import 'package:flutter/material.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';

enum GameKind { coin, dice, pick }

GameKind kindOfGame(ChatGame game) => switch (game) {
      CoinFlipGame() => GameKind.coin,
      DiceRollGame() => GameKind.dice,
      PickGame() => GameKind.pick,
    };

GameKind kindOfRequest(GameRequest request) => switch (request) {
      CoinFlipRequest() => GameKind.coin,
      DiceRollRequest() => GameKind.dice,
      PickRequest() => GameKind.pick,
    };

IconData gameIcon(GameKind kind) => switch (kind) {
      GameKind.coin => Icons.monetization_on_outlined,
      GameKind.dice => Icons.casino_outlined,
      GameKind.pick => Icons.donut_large,
    };

String gameTitle(GameKind kind) => switch (kind) {
      GameKind.coin => 'Coin flip',
      GameKind.dice => 'Dice',
      GameKind.pick => 'Pick for me',
    };

String gameActionLabel(GameKind kind) => switch (kind) {
      GameKind.coin => 'Flip',
      GameKind.dice => 'Roll',
      GameKind.pick => 'Spin',
    };

String playAgainLabel(GameKind kind) => switch (kind) {
      GameKind.coin => 'Flip again',
      GameKind.dice => 'Roll again',
      GameKind.pick => 'Spin again',
    };

String rollingLabel(GameKind kind) => switch (kind) {
      GameKind.coin => 'Flipping…',
      GameKind.dice => 'Rolling…',
      GameKind.pick => 'Spinning…',
    };

/// The big line and the small line shown for a result.
class GameReadout {
  const GameReadout({required this.headline, required this.detail});

  final String headline;
  final String detail;
}

GameReadout gameReadout(ChatGame game) => switch (game) {
      CoinFlipGame(:final face) => GameReadout(
          headline: face == CoinFace.heads ? 'Heads' : 'Tails',
          detail: 'Coin flip',
        ),
      DiceRollGame(:final count, :final sides, :final rolls, :final total) =>
        GameReadout(
          headline: '$total',
          detail: count == 1
              ? 'd$sides'
              : '${rolls.join(' + ')} on ${count}d$sides',
        ),
      PickGame(:final choice, :final options) => GameReadout(
          headline: choice,
          detail: 'from ${options.length} options',
        ),
    };

/// The request that would play the same game again ("Roll again").
GameRequest requestFromGame(ChatGame game) => switch (game) {
      CoinFlipGame() => CoinFlipRequest(prompt: game.prompt),
      DiceRollGame(:final count, :final sides) =>
        DiceRollRequest(count: count, sides: sides, prompt: game.prompt),
      PickGame(:final options) =>
        PickRequest(options: options, prompt: game.prompt),
    };
