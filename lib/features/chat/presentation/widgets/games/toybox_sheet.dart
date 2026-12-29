import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/core/presentation/unfocus_on_tap_outside.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_limits.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/dice_colour_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_painter.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_readout.dart';

/// Toybox: pick a game, set it up, and get back a **normalized**
/// [GameRequest] (or null if dismissed).
class ToyboxSheet extends StatefulWidget {
  const ToyboxSheet({super.key});

  static Future<GameRequest?> show(BuildContext context) =>
      showModalBottomSheet<GameRequest>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const ToyboxSheet(),
      );

  @override
  State<ToyboxSheet> createState() => _ToyboxSheetState();
}

class _ToyboxSheetState extends State<ToyboxSheet> {
  GameKind? _kind;
  final TextEditingController _prompt = TextEditingController();
  int _diceCount = 1;
  int _diceSides = 6;
  final List<TextEditingController> _options = [
    TextEditingController(),
    TextEditingController(),
  ];
  String? _error;

  @override
  void dispose() {
    _prompt.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  void _choose(GameKind? kind) => setState(() {
        _kind = kind;
        _error = null;
      });

  void _submit() {
    final prompt = _prompt.text;
    final GameRequest request = switch (_kind!) {
      GameKind.coin => CoinFlipRequest(prompt: prompt),
      GameKind.dice =>
        DiceRollRequest(count: _diceCount, sides: _diceSides, prompt: prompt),
      GameKind.pick => PickRequest(
          options: [for (final c in _options) c.text],
          prompt: prompt,
        ),
    };
    normalizeGameRequest(request).match(
      (failure) => setState(() => _error = failure.message),
      (normalized) => Navigator.of(context).pop(normalized),
    );
  }

  void _addOption() => setState(() => _options.add(TextEditingController()));

  void _removeOption(int i) {
    final removed = _options[i];
    setState(() => _options.removeAt(i));
    // Dispose after the frame: the old TextField still holds it until rebuilt.
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + insets),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: _kind == null ? _menu(context) : _panel(context, _kind!),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    Widget tile(GameKind kind, String subtitle) => ListTile(
          leading: Icon(gameIcon(kind)),
          title: Text(gameTitle(kind)),
          subtitle: Text(subtitle),
          onTap: () => _choose(kind),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Toybox', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        tile(GameKind.coin, 'Heads or tails'),
        tile(GameKind.dice, 'Roll up to ${GameLimits.maxDice} dice'),
        tile(GameKind.pick, 'Spin a wheel of options'),
      ],
    );
  }

  Widget _panel(BuildContext context, GameKind kind) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => _choose(null),
            ),
            Text(gameTitle(kind), style: theme.textTheme.titleLarge),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _prompt,
          onTapOutside: unfocusOnTapOutside,
          maxLength: GameLimits.maxPromptLength,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Question (optional)',
            hintText: 'Who does the dishes?',
          ),
        ),
        if (kind == GameKind.dice) _diceControls(context),
        if (kind == GameKind.pick) _pickControls(context),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _submit,
          icon: Icon(gameIcon(kind)),
          label: Text(gameActionLabel(kind)),
        ),
      ],
    );
  }

  Widget _diceControls(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('Number of dice'),
            const Spacer(),
            IconButton(
              tooltip: 'Fewer dice',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: _diceCount > GameLimits.minDice
                  ? () => setState(() => _diceCount--)
                  : null,
            ),
            Text('$_diceCount', style: theme.textTheme.titleMedium),
            IconButton(
              tooltip: 'More dice',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _diceCount < GameLimits.maxDice
                  ? () => setState(() => _diceCount++)
                  : null,
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final s in GameLimits.allowedSides)
              ChoiceChip(
                label: Text('d$s'),
                selected: _diceSides == s,
                onSelected: (_) => setState(() => _diceSides = s),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const _DiceColourPicker(),
      ],
    );
  }

  Widget _pickControls(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _options.length; i++)
          Padding(
            key: ObjectKey(_options[i]),
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _options[i],
              onTapOutside: unfocusOnTapOutside,
              maxLength: GameLimits.maxOptionLength,
              decoration: InputDecoration(
                labelText: 'Option ${i + 1}',
                counterText: '',
                suffixIcon: _options.length > GameLimits.minOptions
                    ? IconButton(
                        tooltip: 'Remove option',
                        icon: const Icon(Icons.close),
                        onPressed: () => _removeOption(i),
                      )
                    : null,
              ),
            ),
          ),
        if (_options.length < GameLimits.maxOptions)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addOption,
              icon: const Icon(Icons.add),
              label: const Text('Add option'),
            ),
          ),
      ],
    );
  }
}

class _DiceColourPicker extends ConsumerWidget {
  const _DiceColourPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(diceColourProvider);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Dice colour'),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final colour in DiceColour.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Semantics(
                  button: true,
                  selected: colour == selected,
                  label: colour.label,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () =>
                        ref.read(diceColourProvider.notifier).set(colour),
                    child: Container(
                      width: 48,
                      height: 48,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color:
                            colour == selected ? scheme.primaryContainer : null,
                        border: Border.all(
                          color: colour == selected
                              ? scheme.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: CustomPaint(painter: DieSwatchPainter(colour)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
