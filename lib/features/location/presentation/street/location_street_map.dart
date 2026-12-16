import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_view_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';
import 'package:moonbase_skeleton/features/location/presentation/street/street_target.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_row_tile.dart';

/// Street-level Google map behind the Street button (D9).
///
/// One marker per sharer; yours is blue, and markers older than an hour are
/// faint. Opens on the member last picked, else you or the newest sharer.
/// Picking a row or a marker moves the camera there and shows their name,
/// time and place.
///
/// Google sees which areas this map loads. That trade-off was accepted in
/// Dec 2026; offline street maps are parked as trigger #35.
class LocationStreetMap extends ConsumerStatefulWidget {
  const LocationStreetMap({super.key, required this.rows, this.shared});

  final List<LocationRow> rows;

  /// A point from a chat message. Shown in addition to member markers, and
  /// the camera opens here instead of on a member.
  final SharedMapPoint? shared;

  @override
  ConsumerState<LocationStreetMap> createState() => _LocationStreetMapState();
}

class _LocationStreetMapState extends ConsumerState<LocationStreetMap> {
  GoogleMapController? _map;

  @override
  void dispose() {
    _map?.dispose();
    super.dispose();
  }

  void _select(LocationRow row) {
    final focus = ref.read(locationGlobeFocusProvider.notifier);
    focus.state = (id: row.uid.value, seq: (focus.state?.seq ?? 0) + 1);
  }

  Future<void> _moveTo(LocationRow row) async {
    final map = _map;
    if (map == null) return;
    await guard(
      () => map.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(row.lat, row.lng), kStreetZoom),
      ),
    );
    await guard(() => map.showMarkerInfoWindow(MarkerId(row.uid.value)));
  }

  Set<Marker> _markers() => {
        if (widget.shared != null)
          Marker(
            markerId: const MarkerId('shared-point'),
            position: LatLng(widget.shared!.lat, widget.shared!.lng),
            infoWindow: InfoWindow(title: widget.shared!.label),
          ),
        for (final row in widget.rows)
          Marker(
            markerId: MarkerId(row.uid.value),
            position: LatLng(row.lat, row.lng),
            alpha: row.isStale ? LocationRowTile.staleOpacity : 1,
            icon: row.isMe
                ? BitmapDescriptor.defaultMarkerWithHue(
                    BitmapDescriptor.hueAzure,
                  )
                : BitmapDescriptor.defaultMarker,
            infoWindow: InfoWindow(
              title: row.name,
              snippet: streetSnippet(row),
            ),
            onTap: () => _select(row),
          ),
      };

  @override
  Widget build(BuildContext context) {
    ref.listen<({String id, int seq})?>(locationGlobeFocusProvider, (
      previous,
      next,
    ) {
      if (next == null) return;
      for (final row in widget.rows) {
        if (row.uid.value == next.id) {
          unawaited(_moveTo(row));
          return;
        }
      }
    });

    final target =
        streetTarget(widget.rows, ref.read(locationGlobeFocusProvider)?.id);
    final shared = widget.shared;
    if (target == null && shared == null) return const SizedBox.shrink();
    final camera = shared != null
        ? LatLng(shared.lat, shared.lng)
        : LatLng(target!.lat, target.lng);

    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: camera,
        zoom: kStreetZoom,
      ),
      markers: _markers(),
      onMapCreated: (controller) => _map = controller,
      // Our own markers show where people are; the SDK's blue dot would
      // need its own permission prompt and adds nothing.
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      // Keep people inside MoonBase; Open in Maps on each row hands off.
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      // The map claims every gesture that starts on it, so the home
      // screen's base sidebar never steals a swipe from it.
      gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    );
  }
}
