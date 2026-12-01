import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:moonbase_skeleton/features/calls/presentation/ring_appearance.dart';
import 'package:moonbase_skeleton/features/theme/presentation/providers/theme_providers.dart';

/// Sends the on-screen theme to the ring screen when this mounts and whenever
/// that theme changes.
class RingAppearanceSync extends ConsumerStatefulWidget {
  const RingAppearanceSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RingAppearanceSync> createState() => _RingAppearanceSyncState();
}

class _RingAppearanceSyncState extends ConsumerState<RingAppearanceSync> {
  RingAppearance? _sent;
  Timer? _debounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queue();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(themeControllerProvider);
    return widget.child;
  }

  /// The theme animates between modes. Wait until it settles, then store once.
  void _queue() {
    final RingAppearance next = ringAppearanceFrom(
      Theme.of(context),
      ref.read(themeControllerProvider),
    );
    if (_sent == null) {
      _sent = next;
      unawaited(_send(next));
      return;
    }
    if (next == _sent) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 50), () {
      if (!mounted) return;
      final RingAppearance latest = ringAppearanceFrom(
        Theme.of(context),
        ref.read(themeControllerProvider),
      );
      if (latest == _sent) return;
      _sent = latest;
      unawaited(_send(latest));
    });
  }

  Future<void> _send(RingAppearance appearance) async {
    try {
      await ref.read(ringPresenterProvider).setAppearance(appearance);
    } catch (error, stackTrace) {
      debugPrint('ring appearance failed: $error\n$stackTrace');
      if (identical(_sent, appearance)) _sent = null;
    }
  }
}
