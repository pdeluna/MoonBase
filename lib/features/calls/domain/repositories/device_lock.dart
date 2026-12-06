/// Whether this device's lock screen is currently engaged.
abstract class DeviceLock {
  Future<bool> isDeviceLocked();
}
