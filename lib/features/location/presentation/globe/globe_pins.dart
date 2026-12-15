import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_earth_globe/flutter_earth_globe_controller.dart';
import 'package:flutter_earth_globe/globe_coordinates.dart';
import 'package:flutter_earth_globe/point.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_flight.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';

/// Sharers this close together share one pin on the globe (D11): the same
/// city or metro area, such as Quezon City and Makati, or Tokyo and
/// Yokohama. Fully zoomed in, pins this close would overlap anyway. The
/// street map still shows each sharer at their own spot.
const double kSameCityKm = 50;

const double _earthRadiusKm = 6371;

/// What a globe pin shows: one sharer, or everyone in one city. The status
/// line is "Live · updated …" or "last updated …", so a label tick can
/// replace the pin when that line changes.
@immutable
class GlobePin {
  const GlobePin({
    required this.id,
    required this.lat,
    required this.lng,
    required this.label,
    required this.isMe,
    required this.isStale,
    this.statusLabel = '',
    this.otherIds = const [],
  });

  /// The first member's uid: you, or the newest sharer in the city. Also the
  /// pin's point id on the globe.
  final String id;

  /// The first member's location.
  final double lat;
  final double lng;

  /// The first member's name, plus how many more for a group: "You +2".
  final String label;

  /// Whether you're on this pin.
  final bool isMe;

  /// Whether every location on this pin is over an hour old.
  final bool isStale;

  /// "Live · updated …", or "last updated …" when this pin is not live.
  final String statusLabel;

  /// The other members on this pin, in row order. Empty for one sharer.
  final List<String> otherIds;

  /// Whether the member [uid] is on this pin.
  bool shows(String uid) => uid == id || otherIds.contains(uid);

  @override
  bool operator ==(Object other) =>
      other is GlobePin &&
      other.id == id &&
      other.lat == lat &&
      other.lng == lng &&
      other.label == label &&
      other.isMe == isMe &&
      other.isStale == isStale &&
      other.statusLabel == statusLabel &&
      listEquals(other.otherIds, otherIds);

  @override
  int get hashCode => Object.hash(id, lat, lng, label, isMe, isStale,
      statusLabel, Object.hashAll(otherIds));
}

/// One pin per city (D11). Rows come in display order (you first, then
/// newest first), and each joins the first pin within [kSameCityKm] of it,
/// else starts a new one. So a pin sits where you are, or where the newest
/// sharer in that city is, and the first pin is the one the globe faces
/// when it opens.
List<GlobePin> globePinsFor(List<LocationRow> rows) {
  final cities = <List<LocationRow>>[];
  for (final row in rows) {
    List<LocationRow>? city;
    for (final candidate in cities) {
      if (_kmBetween(candidate.first, row) < kSameCityKm) {
        city = candidate;
        break;
      }
    }
    if (city == null) {
      cities.add([row]);
    } else {
      city.add(row);
    }
  }
  return List<GlobePin>.unmodifiable([
    for (final city in cities) _pinFor(city),
  ]);
}

GlobePin _pinFor(List<LocationRow> city) {
  final first = city.first;
  return GlobePin(
    id: first.uid.value,
    lat: first.lat,
    lng: first.lng,
    label: city.length == 1 ? first.name : '${first.name} +${city.length - 1}',
    isMe: city.any((row) => row.isMe),
    isStale: city.every((row) => row.isStale),
    statusLabel: first.isLive ? 'Live · ${first.agoLabel}' : first.agoLabel,
    otherIds: List<String>.unmodifiable([
      for (final row in city.skip(1)) row.uid.value,
    ]),
  );
}

double _kmBetween(LocationRow a, LocationRow b) =>
    angularDistanceDeg(
      GlobeCoordinates(a.lat, a.lng),
      GlobeCoordinates(b.lat, b.lng),
    ) *
    math.pi /
    180 *
    _earthRadiusKm;

/// Makes [controller]'s points match [to], given that they currently match
/// [from]. Only pins that changed are removed and re-added; a moved pin is
/// one that changed.
void syncGlobePins({
  required FlutterEarthGlobeController controller,
  required List<GlobePin> from,
  required List<GlobePin> to,
  required Point Function(GlobePin pin) pointFor,
}) {
  final keep = to.toSet();
  for (final pin in from) {
    if (!keep.contains(pin)) controller.removePoint(pin.id);
  }
  final had = from.toSet();
  for (final pin in to) {
    if (!had.contains(pin)) controller.addPoint(pointFor(pin));
  }
}
