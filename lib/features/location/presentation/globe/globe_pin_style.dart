/// Name labels show from this zoom in. Zoomed out to the whole Earth they
/// would cover whole countries. The member last picked keeps their label at
/// every zoom.
const double kLabelsFromZoom = 1.5;

bool labelVisibleAt(double zoom, {required bool isFocused}) =>
    isFocused || zoom >= kLabelsFromZoom;
