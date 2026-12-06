import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:moonbase_skeleton/features/location/data/places/place_index.dart';

/// Populated places from GeoNames `cities1000`, gzipped, built by
/// `tool/build_places.dart`. Credit: docs/location/ASSETS.md.
const String kPlacesAsset = 'assets/geo/places.tsv.gz';

/// Loads the bundled places and builds the index off the UI thread.
Future<PlaceIndex> loadPlaceIndex(AssetBundle bundle) async {
  _registerGeoNamesLicense();
  final data = await bundle.load(kPlacesAsset);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return compute(_buildIndex, bytes);
}

PlaceIndex _buildIndex(Uint8List gzipped) {
  final tsv = utf8.decode(gzip.decode(gzipped));
  return PlaceIndex.fromPlaces(parsePlacesTsv(tsv));
}

var _licenseRegistered = false;

/// GeoNames is CC BY 4.0, so it's credited on Flutter's licence page too.
void _registerGeoNamesLicense() {
  if (_licenseRegistered) return;
  _licenseRegistered = true;
  LicenseRegistry.addLicense(
    () => Stream<LicenseEntry>.value(
      const LicenseEntryWithLineBreaks(
        ['GeoNames'],
        'Place names: GeoNames (geonames.org), licensed under the Creative '
            'Commons Attribution 4.0 License.',
      ),
    ),
  );
}
