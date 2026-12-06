import 'package:moonbase_skeleton/features/calls/domain/repositories/device_lock.dart';

/// Always unlocked. Used off Android.
class NoopDeviceLock implements DeviceLock {
  const NoopDeviceLock();

  @override
  Future<bool> isDeviceLocked() async => false;
}
