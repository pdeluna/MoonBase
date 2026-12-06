/// Pin radius (in screen pixels) when zoomed all the way out.
const double kPinMinSize = 2.5;

/// Pin radius at the closest zoom.
const double kPinMaxSize = 7;

/// Your own pin is this much larger than everyone else's.
const double kMyPinExtra = 1;

/// Name labels show from this zoom in. Zoomed out to the whole Earth they
/// would cover whole countries. The pin the globe last flew to keeps its
/// label at every zoom.
const double kLabelsFromZoom = 1.5;

/// Pin radius at [zoom]: small over the whole Earth, larger at region scale.
double pinSizeAt(double zoom, {required bool isMe}) =>
    (kPinMinSize + zoom * 1.1).clamp(kPinMinSize, kPinMaxSize) +
    (isMe ? kMyPinExtra : 0);

bool labelVisibleAt(double zoom, {required bool isFocused}) =>
    isFocused || zoom >= kLabelsFromZoom;

/// Pins are restyled when this changes, not on every zoom frame.
int zoomStyleStep(double zoom) => (zoom * 4).round();
