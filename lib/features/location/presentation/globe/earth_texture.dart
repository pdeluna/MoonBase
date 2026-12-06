/// The globe's two textures (D6, D10), 3600x1800 equirectangular: about
/// 11 km per pixel, and under the 4096 px texture limit of some phones.
/// Bundled so the globe makes no network requests. Credit:
/// docs/location/ASSETS.md.
library;

/// NASA Blue Marble: Next Generation with topography, August 2004.
const String kEarthDayTexture = 'assets/images/earth_day_3600.jpg';

/// NASA Black Marble 2016 (Earth at night).
const String kEarthNightTexture = 'assets/images/earth_night_3600.jpg';
