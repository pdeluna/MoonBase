import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/game_limits.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_physics.dart';

int _onTop(DieShape shape, Vec pose) {
  final m = poseMatrix(pose);
  var best = 0;
  for (var i = 1; i < shape.up.length; i++) {
    if (vDot(m[2], shape.up[i]) > vDot(m[2], shape.up[best])) best = i;
  }
  return best;
}

void _expectApart(DieShape shape, List<Vec> frame, double radius) {
  for (var i = 0; i < frame.length; i++) {
    for (var j = i + 1; j < frame.length; j++) {
      expect(diceOverlap(shape, frame[i], frame[j], radius), isFalse);
    }
  }
}

void _expectRest(DiceThrow t, List<int> values) {
  final shape = DieShape.of(t.sides);
  final rest = t.frames.last;
  for (var i = 0; i < values.length; i++) {
    final top = _onTop(shape, rest[i]);
    expect(top, t.up[i]);
    expect(vDot(poseMatrix(rest[i])[2], shape.up[top]), greaterThan(.999));
    final numbering = dieNumbering(shape, t.up[i], rest[i], values[i]);
    expect(numbering.labels[top], values[i]);
    expect(dieInsideTray(shape, rest[i], t.radius), isTrue);
  }
  _expectApart(shape, rest, t.radius);
}

void main() {
  test('every value can land on top of every die type', () {
    for (final sides in GameLimits.allowedSides) {
      final shape = DieShape.of(sides);
      final t = lightThrow('values', 1, sides);
      for (var up = 0; up < shape.up.length; up++) {
        for (var v = 1; v <= sides; v++) {
          final n = dieNumbering(shape, up, t.frames.last[0], v);
          expect(n.labels[up], v);
          expect(n.labels.toSet(), hasLength(sides));
        }
      }
    }
  });

  test('opposite faces sum to sides + 1', () {
    for (final sides in GameLimits.allowedSides.where((s) => s != 4)) {
      final shape = DieShape.of(sides);
      for (final layout in shape.layouts) {
        for (var i = 0; i < sides; i++) {
          final o = shape.up.indexWhere((u) => vDot(u, shape.up[i]) < -.999);
          expect(layout.labels[i] + layout.labels[o], sides + 1);
        }
      }
    }
  });

  for (final sides in GameLimits.allowedSides) {
    test('d$sides: 1 to 10 dice rest apart in the tray on the right values',
        () {
      for (var n = 1; n <= GameLimits.maxDice; n++) {
        final t = diceThrow('msg-$n', n, sides);
        if (n > (sides <= 8 ? 5 : 3)) {
          expect(t.physics, isFalse);
          expect(t.tries, 0);
        } else {
          expect(t.tries, greaterThan(0));
        }
        _expectRest(t, [for (var i = 0; i < n; i++) (i * 7 + n) % sides + 1]);
      }
    });

    test('d$sides: light roll never overlaps mid-roll', () {
      final shape = DieShape.of(sides);
      for (var n = 2; n <= GameLimits.maxDice; n++) {
        final t = lightThrow('light-$n', n, sides);
        for (final frame in t.frames) {
          _expectApart(shape, frame, t.radius);
        }
      }
    });
  }

  test('a physics throw with no settled try falls back to the light roll', () {
    expect(usesPhysics(3, 12), isTrue);
    final t = diceThrow('fallback', 3, 12, maxTries: 0);
    expect(t.physics, isFalse);
    expect(t.frames, lightThrow('fallback', 3, 12).frames);
    _expectRest(t, const [1, 7, 12]);
  });
}
