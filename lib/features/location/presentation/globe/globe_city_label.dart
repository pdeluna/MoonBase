import 'package:flutter/material.dart';

/// A city on the globe: a small dot with its name beside it (D10).
///
/// Built through the package's `labelBuilder`, which places the widget's
/// bottom centre on the point; a label offset of half the height centres
/// the box on it instead, so the dot, in the middle, sits on the city.
///
/// The box is a fixed size whether or not the name shows, because the
/// package measures a label only once, when it first appears. Purely
/// decoration: it ignores touches, so a drag that starts on a name still
/// turns the globe. Where a sharer's pin stands on the city, the pin's tip
/// marks the spot instead of the dot ([showDot]); the name still shows.
class GlobeCityLabel extends StatelessWidget {
  const GlobeCityLabel({
    super.key,
    required this.name,
    required this.onLeft,
    required this.visible,
    this.showDot = true,
  });

  static const width = 200.0;
  static const height = 16.0;
  static const dotSize = 5.0;

  /// Space between the dot's centre and the name. The build tool's label
  /// boxes (`tool/build_globe_overlay.py`) assume this and [_style]: Roboto
  /// Regular at 10 px, no letter spacing. Change them together.
  static const gap = 6.0;

  static const _style = TextStyle(
    color: Color(0xF2FFFFFF),
    fontFamily: 'Roboto',
    fontSize: 10,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.2,
    shadows: [
      Shadow(color: Color(0xE6000000), blurRadius: 2),
      Shadow(color: Color(0x99000000), blurRadius: 4),
    ],
  );

  final String name;
  final bool onLeft;
  final bool visible;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: width,
        height: height,
        child: visible
            ? Stack(
                children: [
                  if (showDot)
                    Positioned(
                      left: (width - dotSize) / 2,
                      top: (height - dotSize) / 2,
                      child: Container(
                        width: dotSize,
                        height: dotSize,
                        decoration: BoxDecoration(
                          color: const Color(0xF2FFFFFF),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0x99000000),
                            width: 0.5,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: onLeft ? 0 : width / 2 + gap,
                    right: onLeft ? width / 2 + gap : 0,
                    top: 0,
                    bottom: 0,
                    child: Align(
                      alignment: onLeft
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // Map labels keep one size: the build tool spaced
                        // the names for 10 px text.
                        textScaler: TextScaler.noScaling,
                        style: _style,
                      ),
                    ),
                  ),
                ],
              )
            : null,
      ),
    );
  }
}
