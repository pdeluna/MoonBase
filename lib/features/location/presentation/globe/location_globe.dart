import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_earth_globe/flutter_earth_globe.dart';
import 'package:flutter_earth_globe/flutter_earth_globe_controller.dart';
import 'package:flutter_earth_globe/globe_coordinates.dart';
import 'package:flutter_earth_globe/point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/earth_texture.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pins.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_providers.dart';

/// Earth at night, from the moon base: the bundled NASA texture on a
/// starfield, with a pin and a name label per sharer (D6).
///
/// Makes no network requests. Pinch to zoom, drag to turn. Zoom stops
/// around city level; Open in Maps on each row covers street level.
class LocationGlobe extends ConsumerStatefulWidget {
  const LocationGlobe({super.key, required this.pins});

  final List<GlobePin> pins;

  static const meColor = Color(0xFF8AB4FF);
  static const otherColor = Color(0xFFFFFFFF);
  static const staleAlpha = 0.45;
  static const spaceColor = Color(0xFF05060F);

  @override
  ConsumerState<LocationGlobe> createState() => _LocationGlobeState();
}

class _LocationGlobeState extends ConsumerState<LocationGlobe> {
  late final FlutterEarthGlobeController _controller;
  List<GlobePin> _shown = const [];
  var _facedFirstPin = false;

  @override
  void initState() {
    super.initState();
    _controller = FlutterEarthGlobeController(
      surface: const AssetImage(kEarthNightTexture),
      zoom: 0,
      minZoom: -0.5,
      maxZoom: 2.5,
      // Lighting would darken the night side further and hide city lights.
      surfaceLightingEnabled: false,
      atmosphereColor: const Color(0xFF5B7BD5),
      atmosphereOpacity: 0.25,
    );
    _controller.onLoaded = _faceFirstPin;
    _sync(widget.pins);
  }

  @override
  void didUpdateWidget(LocationGlobe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.pins, widget.pins)) {
      _sync(widget.pins);
      if (_controller.isReady) _faceFirstPin();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _sync(List<GlobePin> pins) {
    syncGlobePins(
      controller: _controller,
      from: _shown,
      to: pins,
      pointFor: _pointFor,
    );
    _shown = pins;
  }

  /// Once, when the texture is ready and there's someone to show.
  void _faceFirstPin() {
    if (!mounted || _facedFirstPin || _shown.isEmpty) return;
    _facedFirstPin = true;
    _face(_shown.first);
  }

  void _face(GlobePin pin) {
    _controller.focusOnCoordinates(
      GlobeCoordinates(pin.lat, pin.lng),
      animate: true,
      duration: const Duration(milliseconds: 700),
    );
  }

  Point _pointFor(GlobePin pin) {
    final base = pin.isMe ? LocationGlobe.meColor : LocationGlobe.otherColor;
    final color =
        pin.isStale ? base.withValues(alpha: LocationGlobe.staleAlpha) : base;
    return Point(
      id: pin.id,
      coordinates: GlobeCoordinates(pin.lat, pin.lng),
      isLabelVisible: true,
      labelBuilder: (context, point, isHovering, isVisible) =>
          _PinLabel(text: pin.label, color: color),
      style: PointStyle(
        size: pin.isMe ? 6 : 5,
        color: color,
        // No fade: a changed pin is removed and re-added at once.
        transitionDuration: 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<({String id, int seq})?>(locationGlobeFocusProvider, (
      previous,
      next,
    ) {
      if (next == null || !_controller.isReady) return;
      for (final pin in _shown) {
        if (pin.id == next.id) {
          _face(pin);
          return;
        }
      }
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final radius =
            math.min(constraints.maxWidth, constraints.maxHeight) * 0.42;
        return ColoredBox(
          color: LocationGlobe.spaceColor,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const CustomPaint(painter: _StarfieldPainter()),
              // The home screen's base sidebar opens on any horizontal swipe
              // once it passes the normal 18 px slop. The globe's own drag
              // needs twice that, so the sidebar would win. A smaller slop
              // here lets the globe claim the drag first: swiping the globe
              // turns it, and swiping the list still opens the sidebar.
              MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  gestureSettings: const DeviceGestureSettings(touchSlop: 4),
                ),
                child: FlutterEarthGlobe(
                  controller: _controller,
                  radius: radius,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PinLabel extends StatelessWidget {
  const _PinLabel({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 96),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xB3000000),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 11),
          ),
        ),
      ),
    );
  }
}

/// A fixed scatter of faint stars. Seeded, so it never shimmers on rebuild.
class _StarfieldPainter extends CustomPainter {
  const _StarfieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final paint = Paint()..color = const Color(0x99FFFFFF);
    for (var i = 0; i < 70; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        random.nextDouble() * 1.1 + 0.3,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StarfieldPainter oldDelegate) => false;
}
