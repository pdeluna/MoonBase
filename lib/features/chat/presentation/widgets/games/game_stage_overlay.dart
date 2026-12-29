import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/game_stage_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/dice_colour_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_animations.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_readout.dart';

/// The base-wide reveal. Sits over the message list (not the composer) and
/// shows `gameStageControllerProvider`'s current entry.
///
/// Other people's reveals dismiss on a tap anywhere and after [readoutHold].
/// My own rolling stage and reveal stay until I dismiss them: the dimmed
/// area, the close X, or play-again. Card taps on mine do nothing.
class GameStageOverlay extends ConsumerStatefulWidget {
  const GameStageOverlay({super.key, required this.onPlayAgain});

  /// Plays a new game with the same settings (a new request id).
  final void Function(GameRequest request) onPlayAgain;

  static const readoutHold = Duration(seconds: 4);

  @override
  ConsumerState<GameStageOverlay> createState() => _GameStageOverlayState();
}

class _GameStageOverlayState extends ConsumerState<GameStageOverlay> {
  String? _settledId;
  Timer? _autoDismiss;

  @override
  void dispose() {
    _autoDismiss?.cancel();
    super.dispose();
  }

  void _dismiss() {
    _autoDismiss?.cancel();
    ref.read(gameStageControllerProvider.notifier).dismiss();
  }

  bool _stillCurrent(String id) =>
      ref.read(gameStageControllerProvider).current?.id == id;

  void _onSettled(String id) {
    if (!mounted) return;
    setState(() => _settledId = id);
    _autoDismiss?.cancel();
    final current = ref.read(gameStageControllerProvider).current;
    if (current is! StageReveal || current.id != id || current.isMine) {
      return;
    }
    _autoDismiss = Timer(GameStageOverlay.readoutHold, () {
      if (!mounted) return;
      final now = ref.read(gameStageControllerProvider).current;
      if (now is StageReveal && now.id == id) _dismiss();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entry =
        ref.watch(gameStageControllerProvider.select((s) => s.current));
    if (entry == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final animate = !MediaQuery.of(context).disableAnimations;
    final settled = entry is StageReveal && _settledId == entry.id;
    final mine = switch (entry) {
      StageRolling() => true,
      StageReveal(:final isMine) => isMine,
    };
    final margin = MediaQuery.viewInsetsOf(context).bottom > 0 ? 8.0 : 12.0;
    final dice = entry is StageReveal && entry.game is DiceRollGame;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _dismiss,
      child: ColoredBox(
        color: theme.colorScheme.scrim.withValues(alpha: 0.45),
        child: LayoutBuilder(builder: (context, box) {
          final width = min(340.0, box.maxWidth - 2 * margin);
          return Center(
            child: FittedBox(
              key: const Key('game-stage-scale'),
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                key: const Key('game-stage-card-constraints'),
                constraints: BoxConstraints(maxWidth: width + 2 * margin),
                child: Card(
                  margin: EdgeInsets.all(margin),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: mine ? () {} : null,
                    child: Stack(
                      children: [
                        SizedBox(
                          width: width,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: mine ? 20 + 28 : 20,
                                  ),
                                  child: _StageHeader(entry: entry),
                                ),
                                const SizedBox(height: 16),
                                if (dice)
                                  _stageBody(entry, animate)
                                else
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20),
                                    child: SizedBox(
                                      height: 260,
                                      child: Center(
                                        child: _stageBody(entry, animate),
                                      ),
                                    ),
                                  ),
                                if (entry is StageReveal)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20),
                                    child: IgnorePointer(
                                      ignoring: !settled,
                                      child: AnimatedOpacity(
                                        opacity: settled ? 1 : 0,
                                        duration:
                                            const Duration(milliseconds: 250),
                                        child: _Readout(
                                          reveal: entry,
                                          onPlayAgain: () {
                                            if (!_stillCurrent(entry.id)) {
                                              return;
                                            }
                                            _dismiss();
                                            widget.onPlayAgain(
                                              requestFromGame(entry.game),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (mine)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: IconButton(
                              tooltip: 'Close',
                              onPressed: () {
                                if (!_stillCurrent(entry.id)) return;
                                _dismiss();
                              },
                              icon: Icon(
                                Icons.close,
                                size: 20,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _stageBody(StageEntry entry, bool animate) {
    switch (entry) {
      case StageRolling(:final request):
        return RollingView(
          key: ValueKey('rolling-${entry.id}'),
          kind: kindOfRequest(request),
          animate: animate,
        );
      case StageReveal():
        final key = ValueKey('reveal-${entry.id}');
        void settle() => _onSettled(entry.id);
        final game = entry.game;
        return switch (game) {
          CoinFlipGame(:final face) => CoinFlipView(
              key: key,
              face: face,
              animate: animate,
              onSettled: settle,
            ),
          DiceRollGame(:final rolls, :final sides) => Consumer(
              key: key,
              builder: (context, ref, _) => DiceRollView(
                rolls: rolls,
                sides: sides,
                seed: entry.message.id.value,
                animate: animate,
                colour: ref.watch(diceColourProvider),
                onSettled: settle,
              ),
            ),
          PickGame(:final options, :final index) => PickWheelView(
              key: key,
              options: options,
              index: index,
              seed: entry.message.id.value,
              animate: animate,
              onSettled: settle,
            ),
        };
    }
  }
}

class _StageHeader extends ConsumerWidget {
  const _StageHeader({required this.entry});

  final StageEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final (String? prompt, String who) = switch (entry) {
      StageRolling(:final request) => (request.prompt, 'You'),
      StageReveal(:final message, :final isMine) => (
          message.game?.prompt,
          isMine
              ? 'You'
              : ref
                  .watch(memberPresentationProvider(message.userId.value))
                  .nickname,
        ),
    };
    return Column(
      children: [
        if (prompt != null)
          Text(
            prompt,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        Text(
          '$who played',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({required this.reveal, required this.onPlayAgain});

  final StageReveal reveal;
  final VoidCallback onPlayAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final game = reveal.game;
    final readout = gameReadout(game);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          readout.headline,
          style: theme.textTheme.displaySmall
              ?.copyWith(fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          readout.detail,
          style: theme.textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        if (game.isOffline)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Chip(
              avatar: Icon(Icons.cloud_off, size: 16),
              label: Text('Offline'),
              visualDensity: VisualDensity.compact,
            ),
          ),
        if (reveal.isMine)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.tonal(
              onPressed: onPlayAgain,
              child: Text(playAgainLabel(kindOfGame(game))),
            ),
          ),
      ],
    );
  }
}
