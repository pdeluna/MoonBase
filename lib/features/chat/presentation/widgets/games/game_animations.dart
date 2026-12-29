import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_painter.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_physics.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_motion.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_readout.dart';

/// Runs [controller] to the end (or jumps there when [animate] is false)
/// and calls [onSettled] once the final state is on screen.
void _runToEnd(
  AnimationController controller, {
  required bool animate,
  required VoidCallback? onSettled,
  required bool Function() isMounted,
}) {
  if (!animate) {
    controller.value = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isMounted()) onSettled?.call();
    });
    return;
  }
  controller.forward().whenCompleteOrCancel(() {
    if (isMounted() && controller.isCompleted) onSettled?.call();
  });
}

// ---------------------------------------------------------------- coin

class CoinFlipView extends StatefulWidget {
  const CoinFlipView({
    super.key,
    required this.face,
    required this.animate,
    this.onSettled,
  });

  final CoinFace face;
  final bool animate;
  final VoidCallback? onSettled;

  @override
  State<CoinFlipView> createState() => _CoinFlipViewState();
}

class _CoinFlipViewState extends State<CoinFlipView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final double _endAngle = coinHalfTurns(widget.face) * pi;

  @override
  void initState() {
    super.initState();
    _runToEnd(
      _controller,
      animate: widget.animate,
      onSettled: widget.onSettled,
      isMounted: () => mounted,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, _) {
        final angle = _endAngle * _curve.value;
        final heads = showsHeads(angle);
        final face = _CoinFace(
          label: heads ? 'Heads' : 'Tails',
          color: heads ? scheme.primary : scheme.tertiary,
          onColor: heads ? scheme.onPrimary : scheme.onTertiary,
        );
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateY(angle),
          // The back face would read mirrored; flip it to face the viewer.
          child: heads
              ? face
              : Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationY(pi),
                  child: face,
                ),
        );
      },
    );
  }
}

class _CoinFace extends StatelessWidget {
  const _CoinFace({
    required this.label,
    required this.color,
    required this.onColor,
  });

  final String label;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      height: 150,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: onColor.withValues(alpha: 0.4), width: 6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: onColor,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

// ---------------------------------------------------------------- dice

DiceThrow _isolateThrow((String, int, int) args) =>
    diceThrow(args.$1, args.$2, args.$3);

/// Plays a dice throw on the felt tray. Throws that [usesPhysics] wait on
/// an empty tray while physics runs off the UI thread, for at most 500 ms.
class DiceRollView extends StatefulWidget {
  const DiceRollView({
    super.key,
    required this.rolls,
    required this.sides,
    required this.seed,
    required this.animate,
    required this.colour,
    this.onSettled,
  });

  final List<int> rolls;
  final DiceColour colour;
  final int sides;

  /// The message id: seeds the throw.
  final String seed;
  final bool animate;
  final VoidCallback? onSettled;

  @override
  State<DiceRollView> createState() => _DiceRollViewState();
}

class _DiceRollViewState extends State<DiceRollView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  DiceScene? _scene;

  @override
  void initState() {
    super.initState();
    final count = widget.rolls.length;
    if (!widget.animate || !usesPhysics(count, widget.sides)) {
      _play(lightThrow(widget.seed, count, widget.sides));
    } else {
      _simulate();
    }
  }

  Future<void> _simulate() async {
    final count = widget.rolls.length;
    final result = await guard(
      () => compute(_isolateThrow, (widget.seed, count, widget.sides))
          .timeout(const Duration(milliseconds: 500)),
    );
    if (!mounted) return;
    setState(() => _play(result.match(
          (_) => lightThrow(widget.seed, count, widget.sides),
          (t) => t,
        )));
  }

  @override
  void didUpdateWidget(DiceRollView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final scene = _scene;
    if (scene != null && scene.colour != widget.colour) {
      _scene = DiceScene(scene.motion, widget.rolls, widget.colour);
      scene.dispose();
    }
  }

  void _play(DiceThrow motion) {
    _scene = DiceScene(motion, widget.rolls, widget.colour);
    _controller.duration = motion.duration;
    _runToEnd(
      _controller,
      animate: widget.animate,
      onSettled: widget.onSettled,
      isMounted: () => mounted,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _scene?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: kDiceStageAspect,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: DicePainter(
            scene: _scene,
            progress: _controller,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- wheel

class PickWheelView extends StatefulWidget {
  const PickWheelView({
    super.key,
    required this.options,
    required this.index,
    required this.seed,
    required this.animate,
    this.onSettled,
  });

  final List<String> options;

  /// The server's (or offline roller's) chosen index. The wheel lands here.
  final int index;

  /// The message id: picks the landing spot inside the wedge, the same on
  /// every phone.
  final String seed;
  final bool animate;
  final VoidCallback? onSettled;

  @override
  State<PickWheelView> createState() => _PickWheelViewState();
}

class _PickWheelViewState extends State<PickWheelView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final double _stop = wheelStopAngle(
    optionCount: widget.options.length,
    index: widget.index,
    seed: widget.seed,
  );

  @override
  void initState() {
    super.initState();
    _runToEnd(
      _controller,
      animate: widget.animate,
      onSettled: widget.onSettled,
      isMounted: () => mounted,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = <Color>[
      scheme.primaryContainer,
      scheme.secondaryContainer,
      scheme.tertiaryContainer,
    ];
    const size = 240.0;
    return SizedBox(
      width: size,
      height: size + 16,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 16,
            child: AnimatedBuilder(
              animation: _curve,
              builder: (context, child) => Transform.rotate(
                angle: _stop * _curve.value,
                child: child,
              ),
              child: CustomPaint(
                size: const Size.square(size),
                painter: _WheelPainter(
                  options: widget.options,
                  colors: colors,
                  rim: scheme.outline,
                  textStyle: theme.textTheme.labelMedium!.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
          // Fixed pointer at 12 o'clock.
          Icon(Icons.arrow_drop_down, size: 40, color: scheme.error),
        ],
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter({
    required this.options,
    required this.colors,
    required this.rim,
    required this.textStyle,
  });

  final List<String> options;
  final List<Color> colors;
  final Color rim;
  final TextStyle textStyle;

  Color _colorFor(int i) {
    // Avoid the last wedge matching the first when they touch.
    final n = options.length;
    if (i == n - 1 && n % colors.length == 1) return colors[1];
    return colors[i % colors.length];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final wedge = 2 * pi / options.length;

    for (var i = 0; i < options.length; i++) {
      // Wedge i starts at 12 o'clock and runs clockwise (matches wheelStopAngle).
      final start = -pi / 2 + i * wedge;
      canvas.drawArc(rect, start, wedge, true, Paint()..color = _colorFor(i));

      final label = TextPainter(
        text: TextSpan(text: options[i], style: textStyle),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: radius * 0.62);
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(start + wedge / 2);
      label.paint(canvas, Offset(radius * 0.30, -label.height / 2));
      canvas.restore();
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = rim,
    );
    canvas.drawCircle(center, 8, Paint()..color = rim);
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.options != options ||
      old.colors != colors ||
      old.textStyle != textStyle;
}

// ---------------------------------------------------------------- rolling

/// The requester's stage while the server rolls.
class RollingView extends StatefulWidget {
  const RollingView({super.key, required this.kind, required this.animate});

  final GameKind kind;
  final bool animate;

  @override
  State<RollingView> createState() => _RollingViewState();
}

class _RollingViewState extends State<RollingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RotationTransition(
          turns: _controller,
          child: Icon(
            gameIcon(widget.kind),
            size: 96,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 12),
        Text(rollingLabel(widget.kind), style: theme.textTheme.titleMedium),
      ],
    );
  }
}
