import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/noop_device_lock.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/plugin_device_lock.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/device_lock.dart';

DeviceLock deviceLockForPlatform() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return PluginDeviceLock();
  }
  return const NoopDeviceLock();
}
