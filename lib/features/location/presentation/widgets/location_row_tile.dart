import 'package:flutter/material.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';

/// One sharer: name, "x ago", "approx." when rough (D4), dimmed when older
/// than an hour (D7), and Open in Maps.
class LocationRowTile extends StatelessWidget {
  const LocationRowTile({
    super.key,
    required this.row,
    required this.onOpenMaps,
    this.onTap,
  });

  static const approxLabel = 'approx.';
  static const openMapsLabel = 'Open in Maps';
  static const staleOpacity = 0.5;

  final LocationRow row;
  final VoidCallback onOpenMaps;

  /// Tapping the row (not the Maps button) turns the globe to this member.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final initial =
        row.name.isEmpty ? '?' : row.name.characters.first.toUpperCase();
    return Opacity(
      opacity: row.isStale ? staleOpacity : 1,
      child: ListTile(
        key: ValueKey('location-row-${row.uid.value}'),
        onTap: onTap,
        tileColor:
            row.isMe ? scheme.primaryContainer.withValues(alpha: 0.35) : null,
        leading: CircleAvatar(child: Text(initial)),
        title: Text(row.name),
        subtitle: Row(
          children: [
            Text(row.agoLabel),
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
        trailing: TextButton.icon(
          onPressed: onOpenMaps,
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text(openMapsLabel),
        ),
      ),
    );
  }
}
