import 'dart:math';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';

/// FNV-1a over UTF-16 code units. Stable across runs and devices, unlike
/// `String.hashCode`, so every phone draws the same wheel landing spot.
int stableHash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash;
}

/// Total clockwise rotation (radians) for the Pick wheel so the pointer at
/// 12 o'clock rests inside wedge [index].
///
/// Wedge `i` is painted from `-pi/2 + i * wedge` (12 o'clock, clockwise).
/// A wheel point at clockwise angle `a` (from 12 o'clock) ends at `a + R`
/// after rotating by `R`. The pointer sits at angle 0, so we need
/// `a + R ≡ 0 (mod 2π)`, i.e. `R = turns·2π − a`.
///
/// The landing point is 20%–80% across the wedge, chosen by [seed] (use the
/// message id), so it never sits on a border and every phone matches.
double wheelStopAngle({
  required int optionCount,
  required int index,
  required String seed,
  int fullTurns = 5,
}) {
  final wedge = 2 * pi / optionCount;
  final across = 0.2 + 0.6 * (stableHash(seed) % 1000) / 1000;
  final target = (index + across) * wedge;
  return fullTurns * 2 * pi - target;
}

/// Which wedge is under the 12 o'clock pointer after rotating by [rotation].
/// The inverse of [wheelStopAngle]; used by tests and by reduce-motion.
int wedgeUnderPointer({required int optionCount, required double rotation}) {
  final wedge = 2 * pi / optionCount;
  final pointAt = (-rotation) % (2 * pi); // Dart % on doubles is non-negative
  return (pointAt / wedge).floor() % optionCount;
}

/// Half-turns for the coin flip. An even count lands heads-up, odd tails-up.
int coinHalfTurns(CoinFace face, {int base = 6}) =>
    face == CoinFace.heads ? base : base + 1;

/// Whether the heads side faces the viewer at rotation [angle] (radians).
bool showsHeads(double angle) => cos(angle) >= 0;
