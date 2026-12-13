/// The device photo library. The implementation talks to the platform.
abstract interface class DeviceGallery {
  /// Whether this app can add photos and videos.
  Future<bool> hasAccess();

  /// Asks for add-only access. Returns whether it was granted.
  ///
  /// Does not show a dialog when access was already granted. Callers check
  /// [hasAccess] first so a batch asks only on the first save.
  Future<bool> requestAccess();

  /// Saves the image at [path]. [path] must include a file extension.
  ///
  /// Throws when the platform refuses the save.
  Future<void> saveImage(String path);

  /// Saves the video at [path]. [path] must include a file extension.
  ///
  /// Throws when the platform refuses the save.
  Future<void> saveVideo(String path);
}
