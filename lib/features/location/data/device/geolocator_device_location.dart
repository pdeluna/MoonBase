import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/device_location.dart';

/// [DeviceLocation] on geolocator, foreground only.
///
/// Everything runs inside `guard()`. Geolocator's own exceptions, and the
/// `TimeoutException` from the fix time limit, are turned into location
/// failures here, so `mapException` never sees them. A GPS timeout must
/// never become a `NetworkTimeoutFailure` (A4).
class GeolocatorDeviceLocation implements DeviceLocation {
  GeolocatorDeviceLocation({
    GeolocatorPlatform? platform,
    DateTime Function()? now,
  })  : _platform = platform ?? GeolocatorPlatform.instance,
        _now = now ?? (() => DateTime.now().toUtc());

  final GeolocatorPlatform _platform;
  final DateTime Function() _now;

  @override
  Future<Either<Failure, DeviceFix>> currentFix({
    required bool mayAskPermission,
  }) =>
      guard(() async {
        if (!await _platform.isLocationServiceEnabled()) {
          throw const LocationServicesOffFailure();
        }
        var permission = await _platform.checkPermission();
        if (permission == LocationPermission.denied && mayAskPermission) {
          permission = await _platform.requestPermission();
        }
        if (permission == LocationPermission.deniedForever) {
          throw const LocationPermissionPermanentlyDeniedFailure();
        }
        if (permission != LocationPermission.whileInUse &&
            permission != LocationPermission.always) {
          throw const LocationPermissionFailure();
        }
        return _fix();
      });

  Future<DeviceFix> _fix() async {
    try {
      final position = await _platform.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: kFixTimeLimit,
        ),
      );
      return _toFix(position);
    } on TimeoutException {
      final last = await _platform.getLastKnownPosition();
      if (last != null &&
          _now().difference(last.timestamp.toUtc()) <= kLastKnownMaxAge) {
        return _toFix(last);
      }
      throw const LocationFixUnavailableFailure();
    } on LocationServiceDisabledException {
      throw const LocationServicesOffFailure();
    } on PermissionDeniedException {
      throw const LocationPermissionFailure();
    } on PermissionRequestInProgressException {
      throw const LocationPermissionFailure();
    } on PositionUpdateException {
      throw const LocationFixUnavailableFailure();
    }
  }

  DeviceFix _toFix(Position p) => DeviceFix(
        lat: p.latitude,
        lng: p.longitude,
        accuracyM: p.accuracy,
        capturedAt: p.timestamp.toUtc(),
      );
}
