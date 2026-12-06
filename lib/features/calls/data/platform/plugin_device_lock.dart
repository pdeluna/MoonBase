import 'package:moonbase_ring/moonbase_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/device_lock.dart';

/// Android keyguard via [MoonbaseRing.isDeviceLocked].
class PluginDeviceLock implements DeviceLock {
  PluginDeviceLock({MoonbaseRing? ring}) : _ring = ring ?? MoonbaseRing();

  final MoonbaseRing _ring;

  @override
  Future<bool> isDeviceLocked() => _ring.isDeviceLocked();
}
