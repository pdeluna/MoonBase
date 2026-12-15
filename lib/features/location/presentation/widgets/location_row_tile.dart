import 'package:flutter/material.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';

/// One sharer: name and nearest place, "x ago", "approx." when rough (D4),
/// dimmed when older than an hour (D7), and an Open in Maps button.
class LocationRowTile extends StatelessWidget {
  const LocationRowTile({
    super.key,
    required this.row,
    required this.onOpenMaps,
    this.onTap,
  });

  static const approxLabel = 'approx.';
  static const liveLabel = 'Live';
  static const openMapsLabel = 'Open in Maps';
  static const staleOpacity = 0.5;

  final LocationRow row;
  final VoidCallback onOpenMaps;

  /// Tapping the row (not the Maps button) flies the globe to this member.
  final VoidCallback? onTap;

  /// "near Shibuya". The nearest populated place, looked up on this phone.
  static String placeText(String place) => 'near $place';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final initial =
        row.name.isEmpty ? '?' : row.name.characters.first.toUpperCase();
    final place = row.place;
    return Opacity(
      opacity: row.isStale ? staleOpacity : 1,
      child: ListTile(
        key: ValueKey('location-row-${row.uid.value}'),
        dense: true,
        onTap: onTap,
        tileColor:
            row.isMe ? scheme.primaryContainer.withValues(alpha: 0.35) : null,
        leading: CircleAvatar(child: Text(initial)),
        title: Row(
          children: [
            Flexible(
              child:
                  Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (place != null) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  placeText(place),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ],
        ),
        subtitle: Row(
          children: [
            Flexible(
              child: Text(
                row.agoLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (row.isLive) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  liveLabel,
                  style: text.labelSmall
                      ?.copyWith(color: scheme.onPrimaryContainer),
                ),
              ),
            ],
            if (row.isApproximate) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  approxLabel,
                  style: text.labelSmall
                      ?.copyWith(color: scheme.onTertiaryContainer),
                ),
              ),
            ],
          ],
        ),
        trailing: IconButton(
          tooltip: openMapsLabel,
          onPressed: onOpenMaps,
          icon: const Icon(Icons.map_outlined),
        ),
      ),
    );
  }
}
