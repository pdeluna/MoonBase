import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/chat/data/dice_colour_prefs.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_painter.dart';

/// The colour this phone draws every die in.
final diceColourProvider = NotifierProvider<DiceColourController, DiceColour>(
    DiceColourController.new);

class DiceColourController extends Notifier<DiceColour> {
  @override
  DiceColour build() {
    final saved = savedDiceColour(ref.watch(sharedPrefsProvider));
    return DiceColour.values.asNameMap()[saved] ?? DiceColour.moonstone;
  }

  Future<void> set(DiceColour colour) async {
    state = colour;
    await ref.read(sharedPrefsProvider).setString(diceColourKey, colour.name);
  }
}
