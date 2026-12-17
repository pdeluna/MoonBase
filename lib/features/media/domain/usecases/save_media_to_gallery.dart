import 'dart:async';
import 'dart:io';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/device_gallery.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

/// How long one download may run before that item counts as failed.
///
/// A photo waits 60 seconds. A video waits 5 minutes when its size is
/// unknown, and otherwise 60 seconds plus 2 seconds per megabyte.
Duration downloadTimeoutFor(MediaRef media) {
  if (media.type != MediaType.video) return const Duration(seconds: 60);
  final bytes = media.sizeBytes;
  if (bytes == null || bytes <= 0) return const Duration(minutes: 5);
  final megabytes = (bytes + (1024 * 1024) - 1) ~/ (1024 * 1024);
  return Duration(seconds: 60 + megabytes * 2);
}

/// Copies one photo or video into the device gallery, then deletes the copy.
///
/// The gallery receives a temp file path, never the stored original and
/// never the bytes. A download is streamed to that file and gives up at
/// [downloadTimeoutFor]. Permission is requested only when
/// [DeviceGallery.hasAccess] is false, so a batch asks on the first save.
class SaveMediaToGallery implements UseCase<void, MediaRef> {
  SaveMediaToGallery({
    required MediaStorage storage,
    required DeviceGallery gallery,
    Directory? tempDirectory,
    Duration Function(MediaRef media)? downloadTimeout,
  })  : _storage = storage,
        _gallery = gallery,
        _temp = tempDirectory ?? Directory.systemTemp,
        _downloadTimeout = downloadTimeout ?? downloadTimeoutFor;

  final MediaStorage _storage;
  final DeviceGallery _gallery;
  final Directory _temp;
  final Duration Function(MediaRef media) _downloadTimeout;

  @override
  Future<Either<Failure, void>> call(MediaRef media) =>
      _save(media, isCancelled: null);

  Future<Either<Failure, void>> _save(
    MediaRef media, {
    required bool Function()? isCancelled,
  }) =>
      guardVoid(() async {
        if (isCancelled?.call() == true) throw const _SaveCancelled();
        if (!await _gallery.hasAccess()) {
          final granted = await _gallery.requestAccess();
          if (!granted) {
            throw const PermissionDeniedFailure(
              'MoonBase needs permission to save photos.',
            );
          }
        }
        final file = await _copyToTemp(media, isCancelled: isCancelled);
        try {
          if (isCancelled?.call() == true) throw const _SaveCancelled();
          if (media.type == MediaType.video) {
            await _gallery.saveVideo(file.path);
          } else {
            await _gallery.saveImage(file.path);
          }
        } finally {
          if (file.existsSync()) await file.delete();
        }
      });

  /// Saves [items] in order. Returns how many were saved.
  ///
  /// Cancel before the next item, or during a download, stops the batch.
  /// A download that hits its timeout is not saved and the batch continues.
  /// Any other failure stops the batch.
  Future<Either<Failure, int>> saveAll(
    List<MediaRef> items, {
    required bool Function() isCancelled,
    void Function(int saved, int total)? onSaved,
  }) async {
    var saved = 0;
    for (final item in items) {
      if (isCancelled()) break;
      final result = await _save(item, isCancelled: isCancelled);
      final failure = result.fold<Failure?>((f) => f, (_) => null);
      if (failure is _SaveCancelled) return Right(saved);
      if (failure is NetworkTimeoutFailure) continue;
      if (failure != null) return Left(failure);
      saved++;
      onSaved?.call(saved, items.length);
    }
    return Right(saved);
  }

  Future<File> _copyToTemp(
    MediaRef media, {
    required bool Function()? isCancelled,
  }) async {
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
        await _download(
          parsed,
          file,
          _downloadTimeout(media),
          isCancelled,
        );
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

  Future<void> _download(
    Uri uri,
    File file,
    Duration timeout,
    bool Function()? isCancelled,
  ) async {
    final client = HttpClient();
    final done = Completer<void>();
    final timer = Timer(timeout, () {
      client.close(force: true);
      if (!done.isCompleted) {
        done.completeError(TimeoutException('download', timeout));
      }
    });
    final poll = isCancelled == null
        ? null
        : Timer.periodic(const Duration(milliseconds: 50), (_) {
            if (!isCancelled()) return;
            client.close(force: true);
            if (!done.isCompleted) done.completeError(const _SaveCancelled());
          });
    unawaited(() async {
      try {
        await _read(client, uri, file);
        if (!done.isCompleted) done.complete();
      } catch (error, stack) {
        if (!done.isCompleted) done.completeError(error, stack);
      }
    }());
    try {
      await done.future;
    } finally {
      timer.cancel();
      poll?.cancel();
      client.close(force: true);
    }
  }

  Future<void> _read(HttpClient client, Uri uri, File file) async {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw const UnknownFailure("Couldn't save that.");
    }
    await response.pipe(file.openWrite());
  }

  String _extension(MediaRef media) {
    final name = media.storageKey;
    final slash = name.lastIndexOf('/');
    final dot = name.lastIndexOf('.');
    if (dot > slash && dot < name.length - 1) return name.substring(dot);
    return media.type == MediaType.video ? '.mp4' : '.jpg';
  }
}

class _SaveCancelled extends Failure {
  const _SaveCancelled() : super('Cancelled');
}
