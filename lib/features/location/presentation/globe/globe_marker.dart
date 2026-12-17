import 'package:flutter/material.dart';

import 'package:moonbase_skeleton/features/location/presentation/globe/location_globe.dart';

/// A sharer on the globe: a map pin with their name above it.
///
/// Built through the package's `labelBuilder`, which places the widget's
/// bottom centre on the point, so the pin's tip marks the location. It's a
/// Flutter widget, so it keeps the same screen size at every zoom.
///
/// The box is a fixed size whether or not the name shows: the package
/// measures a label once, when it first appears, and a box that changed
/// size would then be placed wrongly.
class GlobeMarker extends StatelessWidget {
  const GlobeMarker({
    super.key,
    required this.label,
    required this.statusLabel,
    required this.isMe,
    required this.isStale,
    required this.showLabel,
    required this.onTap,
  });

  static const width = 120.0;
  static const height = 76.0;
  static const pinSize = 32.0;

  /// The pin glyph's tip sits about 2 px above the bottom of its box; this
  /// moves the marker down so the tip lands on the point.
  static const tipOffset = -2.0;

  final String label;
  final String statusLabel;
  final bool isMe;
  final bool isStale;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isMe ? LocationGlobe.meColor : LocationGlobe.otherColor;
    return Opacity(
      opacity: isStale ? LocationGlobe.staleAlpha : 1,
      child: SizedBox(
        width: width,
        height: height,
        child: GestureDetector(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Opacity(
                opacity: showLabel ? 1 : 0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: width - 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xCC000000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: color, fontSize: 11),
                      ),
                    ),
                  ),
                ),
              ),
              Text(
                statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color.withValues(alpha: showLabel ? 1 : 0),
                  fontSize: 10,
                ),
              ),
              Icon(
                Icons.location_on,
                size: pinSize,
                color: color,
                // A tight dark edge, then a soft one, so the pin stands out on
                // daylit ocean and cloud as well as on the night side.
                shadows: const [
                  Shadow(color: Color(0xE6000000), blurRadius: 1.5),
                  Shadow(color: Color(0x99000000), blurRadius: 5),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
