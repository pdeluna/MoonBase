import 'dart:io';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/device_gallery.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

/// Copies one photo or video into the device gallery, then deletes the copy.
///
/// The gallery receives a temp file path, never the stored original and
/// never the bytes. A download is streamed to that file. Permission is
/// requested only when [DeviceGallery.hasAccess] is false, so a batch
/// asks on the first save.
class SaveMediaToGallery implements UseCase<void, MediaRef> {
  SaveMediaToGallery({
    required MediaStorage storage,
    required DeviceGallery gallery,
    Directory? tempDirectory,
  })  : _storage = storage,
        _gallery = gallery,
        _temp = tempDirectory ?? Directory.systemTemp;

  final MediaStorage _storage;
  final DeviceGallery _gallery;
  final Directory _temp;

  @override
  Future<Either<Failure, void>> call(MediaRef media) => guardVoid(() async {
        if (!await _gallery.hasAccess()) {
          final granted = await _gallery.requestAccess();
          if (!granted) {
            throw const PermissionDeniedFailure(
              'MoonBase needs permission to save photos.',
            );
          }
        }
        final file = await _copyToTemp(media);
        try {
          if (media.type == MediaType.video) {
            await _gallery.saveVideo(file.path);
          } else {
            await _gallery.saveImage(file.path);
          }
        } finally {
          if (file.existsSync()) await file.delete();
        }
      });

  /// Saves [items] in order. Stops when [isCancelled] is true before the
  /// next item, or when a save fails. The in-flight item finishes.
  /// Returns how many were saved.
  Future<Either<Failure, int>> saveAll(
    List<MediaRef> items, {
    required bool Function() isCancelled,
    void Function(int saved, int total)? onSaved,
  }) async {
    var saved = 0;
    for (final item in items) {
      if (isCancelled()) break;
      final result = await call(item);
      final failure = result.fold<Failure?>((f) => f, (_) => null);
      if (failure != null) return Left(failure);
      saved++;
      onSaved?.call(saved, items.length);
    }
    return Right(saved);
  }

  Future<File> _copyToTemp(MediaRef media) async {
    final uri = await _storage.resolveUri(media.storageKey);
    final file = File(
      '${_temp.path}${Platform.pathSeparator}'
      'moonbase-save-${media.id.value}-'
      '${DateTime.now().microsecondsSinceEpoch}${_extension(media)}',
    );
    try {
      final parsed = Uri.tryParse(uri);
      if (parsed != null &&
          (parsed.scheme == 'http' || parsed.scheme == 'https')) {
        await _download(parsed, file);
      } else {
        final source = parsed != null && parsed.scheme == 'file'
            ? File.fromUri(parsed)
            : File(uri);
        await source.copy(file.path);
      }
    } catch (e) {
      if (file.existsSync()) await file.delete();
      rethrow;
    }
    return file;
  }

  Future<void> _download(Uri uri, File file) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw const UnknownFailure("Couldn't save that.");
      }
      await response.pipe(file.openWrite());
    } finally {
      client.close();
    }
  }

  String _extension(MediaRef media) {
    final name = media.storageKey;
    final slash = name.lastIndexOf('/');
    final dot = name.lastIndexOf('.');
    if (dot > slash && dot < name.length - 1) return name.substring(dot);
    return media.type == MediaType.video ? '.mp4' : '.jpg';
  }
}
