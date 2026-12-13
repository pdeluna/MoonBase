import 'package:gal/gal.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/device_gallery.dart';

/// [DeviceGallery] over `gal`. Add-only: no album, so iOS asks with
/// `NSPhotoLibraryAddUsageDescription`.
class GalDeviceGallery implements DeviceGallery {
  @override
  Future<bool> hasAccess() => Gal.hasAccess();

  @override
  Future<bool> requestAccess() => Gal.requestAccess();

  @override
  Future<void> saveImage(String path) => _put(() => Gal.putImage(path));

  @override
  Future<void> saveVideo(String path) => _put(() => Gal.putVideo(path));

  /// `gal` throws [GalException]. Callers guard; this turns the plugin
  /// error into a [Failure] first.
  Future<void> _put(Future<void> Function() write) async {
    try {
      await write();
    } on GalException catch (e) {
      switch (e.type) {
        case GalExceptionType.accessDenied:
          throw PermissionDeniedFailure(
            'MoonBase needs permission to save photos.',
            e.toString(),
          );
        case GalExceptionType.notEnoughSpace:
          throw const UnknownFailure('This phone is out of space.');
        case GalExceptionType.notSupportedFormat:
          throw const UnknownFailure("That file can't be saved.");
        case GalExceptionType.unexpected:
          throw const UnknownFailure("Couldn't save that.");
      }
    }
  }
}
