import 'dart:async';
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
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_city_label.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_flight.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_marker.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_overlay.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_overlay_layers.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pin_style.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pins.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/sun_position.dart';

/// The `MediaQuery` the globe sees inside its panel.
///
/// `flutter_earth_globe` sizes its canvas from `MediaQuery.size`, assuming
/// the globe fills the screen. Inside a panel that puts the sphere's centre
/// half a screen down, outside the panel, so only the stars show. Giving
/// the globe the panel's size keeps the sphere centred in it.
///
/// The smaller touch slop lets the globe claim a horizontal swipe before
/// the home screen's base sidebar does (18 px slop; the globe's drag would
/// otherwise need 36 px). Swiping the list still opens the sidebar.
MediaQueryData globePanelMediaQuery(MediaQueryData outer, Size panel) =>
    outer.copyWith(
      size: panel,
      gestureSettings: const DeviceGestureSettings(touchSlop: 4),
    );

/// Earth as it is right now, from the moon base (D6, D10): daylight where
/// the sun is up and city lights where it's night, from two bundled NASA
/// textures, on a starfield. Thin country lines, province and state lines
/// for the countries in the overlay, and major city names from region
/// scale. One pin per city: sharers in the same city share it (D11).
///
/// Opens by flying in to the first pin (you, or the newest sharer). Tapping
/// a row or a pin flies to that member: the globe turns and zooms together,
/// pulling back halfway on long flights. Pinch to zoom, drag to turn.
///
/// Each sharer is a map-pin marker ([GlobeMarker]) that keeps the same
/// screen size at every zoom; names show from region scale, plus the person
/// last picked. Where a sharer's pin stands on a city, the pin replaces
/// the city's dot; the name still shows.
/// Makes no network requests.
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

class _LocationGlobeState extends ConsumerState<LocationGlobe>
    with SingleTickerProviderStateMixin {
  late final FlutterEarthGlobeController _controller;
  late final AnimationController _flight;
  List<GlobePin> _shown = const [];
  var _flewToFirstPin = false;
  GlobeCoordinates? _focused;
  var _flightFromZoom = 0.0;
  var _flightDip = 0.0;
  String? _focusedId;
  GlobeOverlay? _overlay;
  var _provinceLinesShown = false;
  Timer? _sunTimer;

  /// The globe's radius at zoom 0, from the last layout. City names read it
  /// to tell how close a pin is on screen.
  var _baseRadius = 0.0;

  @override
  void initState() {
    super.initState();
    final sun = packageSunPosition(DateTime.now());
    _controller = FlutterEarthGlobeController(
      surface: const AssetImage(kEarthDayTexture),
      nightSurface: const AssetImage(kEarthNightTexture),
      // The night side follows the real sun, which we work out and move
      // ourselves every minute (_moveSun): the package's own real-time sun
      // ends up on the mirror-image side of the Earth (see sun_position.dart).
      isDayNightCycleEnabled: true,
      sunLatitude: sun.latitude,
      sunLongitude: sun.longitude,
      // About 6 degrees of twilight either side of the line between day
      // and night, like civil twilight.
      dayNightBlendFactor: 0.2,
      zoom: 0,
      minZoom: -0.5,
      maxZoom: kGlobeMaxZoom,
      // The day and night blend is the lighting; the package's fixed light
      // from the top left would disagree with the sun.
      surfaceLightingEnabled: false,
      atmosphereColor: const Color(0xFF5B7BD5),
      atmosphereOpacity: 0.25,
      // The package lays out its glow as a box this fraction of the radius
      // wider than the globe. From about zoom 2.3 that box is wider than the
      // globe's canvas, which shifts the drawn Earth (and its lines) right
      // and down against the pins and city names: 20 px at zoom 3, 32 px at
      // 3.5. With no spread the box is the globe's own size; the glow's blur
      // still draws outside it.
      atmosphereThickness: 0,
    );
    _flight = AnimationController(vsync: this, duration: kGlobeFlyDuration)
      ..addListener(_onFlightTick);
    _controller.onLoaded = _flyToFirstPin;
    _sunTimer = Timer.periodic(const Duration(minutes: 1), (_) => _moveSun());
    _sync(widget.pins);
    // Loaded once per session; on later visits it's already there. If it
    // ever fails to load, the globe simply shows without it.
    ref.listenManual<AsyncValue<GlobeOverlay>>(
      globeOverlayProvider,
      (previous, next) {
        final overlay = next.valueOrNull;
        if (overlay != null) _addOverlay(overlay);
      },
      fireImmediately: true,
    );
  }

  @override
  void didUpdateWidget(LocationGlobe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.pins, widget.pins)) {
      _sync(widget.pins);
      if (_controller.isReady) _flyToFirstPin();
    }
  }

  @override
  void dispose() {
    _sunTimer?.cancel();
    _flight.dispose();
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

  /// Once, when the globe is ready: to the member last picked, else the first pin.
  void _flyToFirstPin() {
    if (!mounted || _flewToFirstPin || _shown.isEmpty) return;
    _flewToFirstPin = true;
    final pickedId = ref.read(locationGlobeFocusProvider)?.id;
    var start = _shown.first;
    for (final pin in _shown) {
      if (pickedId != null && pin.shows(pickedId)) start = pin;
    }
    _flyTo(start);
  }

  void _flyTo(GlobePin pin) {
    if (!mounted) return;
    final target = GlobeCoordinates(pin.lat, pin.lng);
    _flightFromZoom = _controller.zoom;
    _flightDip = flyDip(from: _focused, to: target);
    _focused = target;
    // Read by the marker builders on the globe's next frame; the flight
    // below changes the zoom every frame, which rebuilds them.
    _focusedId = pin.id;
    _controller.focusOnCoordinates(
      target,
      animate: true,
      duration: kGlobeFlyDuration,
      curve: Curves.easeInOutCubic,
    );
    _flight.forward(from: 0);
  }

  void _onFlightTick() {
    final t = Curves.easeInOutCubic.transform(_flight.value);
    _controller.setZoom(
      flyZoomAt(t, from: _flightFromZoom, to: kGlobeFocusZoom, dip: _flightDip),
    );
    // setZoom doesn't call onZoomChanged; only pinches and the package's
    // own animations do.
    _syncProvinceLines();
  }

  /// The sun moves a quarter of a degree a minute.
  void _moveSun() {
    final sun = packageSunPosition(DateTime.now());
    _controller.setSunPosition(
        longitude: sun.longitude, latitude: sun.latitude);
  }

  void _addOverlay(GlobeOverlay overlay) {
    if (_overlay != null) return;
    _overlay = overlay;
    _provinceLinesShown = _controller.zoom >= kProvinceLinesFromZoom;
    _controller.addRegions([
      linesRegion(
        id: kCountryLinesId,
        lines: overlay.countryLines,
        color: kCountryLineColor,
        width: kCountryLineWidth,
        isVisible: true,
      ),
      linesRegion(
        id: kProvinceLinesId,
        lines: overlay.provinceLines,
        color: kProvinceLineColor,
        width: kProvinceLineWidth,
        isVisible: _provinceLinesShown,
      ),
    ]);
    for (var i = 0; i < overlay.cities.length; i++) {
      _controller.addPoint(_cityPointFor(i, overlay.cities[i]));
    }
  }

  /// Shows province and state lines from [kProvinceLinesFromZoom] in. Only
  /// touches the controller when the zoom crosses that line.
  void _syncProvinceLines() {
    if (_overlay == null) return;
    final show = _controller.zoom >= kProvinceLinesFromZoom;
    if (show == _provinceLinesShown) return;
    _provinceLinesShown = show;
    if (show) {
      _controller.showRegions([kProvinceLinesId]);
    } else {
      _controller.hideRegions([kProvinceLinesId]);
    }
  }

  void _select(GlobePin pin) {
    final focus = ref.read(locationGlobeFocusProvider.notifier);
    focus.state = (id: pin.id, seq: (focus.state?.seq ?? 0) + 1);
  }

  Point _pointFor(GlobePin pin) => Point(
        id: pin.id,
        coordinates: GlobeCoordinates(pin.lat, pin.lng),
        // The package's own point is a flat disc scaled by globe radius / 150,
        // so it swelled into a blob when zoomed in. It's made invisible; the
        // marker widget is the pin, at a constant screen size.
        style: const PointStyle(
          size: 1,
          color: Color(0x00000000),
          transitionDuration: 0,
        ),
        isLabelVisible: true,
        labelOffset: const Offset(0, GlobeMarker.tipOffset),
        labelBuilder: (context, point, isHovering, isVisible) => GlobeMarker(
          label: pin.label,
          statusLabel: pin.statusLabel,
          isMe: pin.isMe,
          isStale: pin.isStale,
          showLabel: labelVisibleAt(
            _controller.zoom,
            isFocused: pin.id == _focusedId,
          ),
          onTap: () => _select(pin),
        ),
      );

  /// Cities use the same invisible point as pins, with [GlobeCityLabel] as
  /// the label. Ids can't clash with a member's uid, which has no colon.
  Point _cityPointFor(int index, GlobeCity city) => Point(
        id: 'city:$index',
        coordinates: GlobeCoordinates(city.lat, city.lng),
        style: const PointStyle(
          size: 1,
          color: Color(0x00000000),
          transitionDuration: 0,
        ),
        isLabelVisible: true,
        labelOffset: const Offset(0, -GlobeCityLabel.height / 2),
        labelBuilder: (context, point, isHovering, isVisible) => GlobeCityLabel(
          name: city.name,
          onLeft: city.labelOnLeft,
          visible: _controller.zoom >= city.minZoom,
          showDot: !isCityUnderPin(
            city,
            _shown,
            globeRadius: _baseRadius * math.pow(2, _controller.zoom),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    ref.listen<({String id, int seq})?>(locationGlobeFocusProvider, (
      previous,
      next,
    ) {
      if (next == null || !_controller.isReady) return;
      for (final pin in _shown) {
        if (pin.shows(next.id)) {
          _flyTo(pin);
          return;
        }
      }
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final panel = Size(constraints.maxWidth, constraints.maxHeight);
        final radius = math.min(panel.width, panel.height) * 0.42;
        _baseRadius = radius;
        return ClipRect(
          child: ColoredBox(
            color: LocationGlobe.spaceColor,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: _StarfieldPainter()),
                MediaQuery(
                  data: globePanelMediaQuery(MediaQuery.of(context), panel),
                  child: FlutterEarthGlobe(
                    controller: _controller,
                    radius: radius,
                    onZoomChanged: (_) => _syncProvinceLines(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
