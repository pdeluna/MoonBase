import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_row_tile.dart';

/// Google Maps zoom for the street map: a few streets around the person.
const double kStreetZoom = 16;

/// The row the street map centres on: the member last picked (row, globe
/// pin or map marker), else the first row (you, or the newest sharer).
LocationRow? streetTarget(List<LocationRow> rows, String? selectedId) {
  if (rows.isEmpty) return null;
  if (selectedId != null) {
    for (final row in rows) {
      if (row.uid.value == selectedId) return row;
    }
  }
  return rows.first;
}

/// The marker's info line: the row's status, then " · near Shibuya".
String streetSnippet(LocationRow row) {
  final place = row.place;
  return place == null
      ? row.agoLabel
      : '${row.agoLabel} · ${LocationRowTile.placeText(place)}';
}
