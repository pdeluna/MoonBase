import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';

/// Shown when the list comes from the phone's cache (R5), after a short
/// delay so a fast cache-to-live switch doesn't flash it. Hidden when there
/// are no rows: an empty cold cache isn't "locations saved on this device".
/// Same posture as `CachedEventsBanner`.
class CachedLocationsBanner extends StatefulWidget {
  const CachedLocationsBanner({
    super.key,
    required this.freshness,
    required this.hasRows,
  });

  static const delay = Duration(milliseconds: 400);
  static const copy = 'Showing locations saved on this device.';

  final LocationFreshness freshness;
  final bool hasRows;

  @override
  State<CachedLocationsBanner> createState() => _CachedLocationsBannerState();
}

class _CachedLocationsBannerState extends State<CachedLocationsBanner> {
  Timer? _timer;
  var _visible = false;

  bool get _shouldArm =>
      widget.freshness == LocationFreshness.cached && widget.hasRows;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(CachedLocationsBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.freshness != widget.freshness ||
        oldWidget.hasRows != widget.hasRows) {
      _sync();
    }
  }

  void _sync() {
    _timer?.cancel();
    _timer = null;
    if (_shouldArm) {
      _timer = Timer(CachedLocationsBanner.delay, () {
        if (mounted) setState(() => _visible = true);
      });
    } else if (_visible) {
      setState(() => _visible = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              color: scheme.onSecondaryContainer,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                CachedLocationsBanner.copy,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: scheme.onSecondaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
