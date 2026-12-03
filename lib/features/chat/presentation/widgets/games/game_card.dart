import 'package:flutter/material.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_readout.dart';

/// A game result inside a chat bubble. Rendered from [game], never from the
/// message's text.
class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, required this.textColor});

  final ChatGame game;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final g = game;
    final readout = gameReadout(g);
    final playedAt = g.playedAt;
    final prompt = g.prompt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (prompt != null) ...[
          Text(
            prompt,
            style: theme.textTheme.bodySmall?.copyWith(
              color: textColor,
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 4),
        ],
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(gameIcon(kindOfGame(g)), size: 20, color: textColor),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                readout.headline,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        Text(
          readout.detail,
          style: theme.textTheme.bodySmall?.copyWith(
            color: textColor.withValues(alpha: 0.8),
          ),
        ),
        if (g is PickGame) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (var i = 0; i < g.options.length; i++)
                _OptionChip(
                  label: g.options[i],
                  chosen: i == g.index,
                  color: textColor,
                ),
            ],
          ),
        ],
        if (g.isOffline) ...[
          const SizedBox(height: 4),
          Text(
            playedAt == null
                ? 'Offline'
                : 'Rolled offline · '
                    '${TimeOfDay.fromDateTime(playedAt.toLocal()).format(context)}',
            style: theme.textTheme.labelSmall?.copyWith(color: textColor),
          ),
        ],
      ],
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.chosen,
    required this.color,
  });

  final String label;
  final bool chosen;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 160),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: chosen ? color.withValues(alpha: 0.18) : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: chosen ? 0.6 : 0.3)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: chosen ? FontWeight.w700 : FontWeight.w400,
            ),
      ),
    );
  }
}
