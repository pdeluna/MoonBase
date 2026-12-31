import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:video_compress_next/video_compress_next.dart';

import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/media/data/datasources/remote_media_storage.dart';
import 'package:moonbase_skeleton/features/media/data/firebase_storage_path.dart';
import 'package:moonbase_skeleton/features/media/data/video_transcoder.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_constraints.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

/// Compresses [bytes] to JPEG. Returns null when the codec cannot decode.
///
/// **HEIC:** not proven on our Android test device — verify on iOS build day.
/// Failure path is [MediaUnsupportedFailure] from [FirebaseMediaStorage.putBytes].
typedef JpegCompressFn = Future<Uint8List?> Function(
  Uint8List bytes, {
  required int quality,
  required int maxEdge,
});

/// Uploads JPEG bytes to a Storage object path with explicit content-type.
typedef StoragePutFn = Future<void> Function({
  required String path,
  required Uint8List bytes,
  required String contentType,
  MediaUploadControl? control,
});

/// Uploads a local file to a Storage object path with explicit content-type.
typedef StoragePutFileFn = Future<void> Function({
  required String path,
  required String filePath,
  required String contentType,
  MediaUploadControl? control,
});

/// Resolves a Storage object [path] to a short-lived HTTPS download URL.
typedef StorageGetDownloadUrlFn = Future<String> Function(String path);

/// Dart-side await cap for [FirebaseMediaStorage.resolveUri] / getDownloadURL.
///
/// Ordered after `kFirebaseStorageMaxOperationRetry` (15s native retry budget)
/// on purpose — they bound different things (native retry vs Dart
/// `Future.timeout`) and **must not be set equal**. Native 15s is the expected
/// terminator; this 20s timeout is a backstop if the native layer never
/// returns. Either can legitimately be absent (this default is unused when
/// tests inject [FirebaseMediaStorage.resolveTimeout]; native caps are unused
/// when getDownloadURL is stubbed).
const Duration kFirebaseMediaResolveTimeout = Duration(seconds: 20);

/// Dart-side await cap for video [putFile] (slow networks / large clips).
///
/// Native `setMaxUploadRetryTime` is process-wide (60s) and has no per-call
/// override in the FlutterFire API — leave it as-is; this Dart timeout is the
/// video-specific gate.
const Duration kFirebaseMediaVideoUploadTimeout = Duration(minutes: 5);

/// Share of a video send spent in compress. The rest is the video upload.
const double kVideoPrepareProgressShare = 0.4;

/// Max bytes for a derived `{uuid}.poster.jpg` (matches `storage.rules`).
const int kVideoPosterMaxBytes = 1 * 1024 * 1024;

/// Long-edge / JPEG quality for chat video posters.
const int kVideoPosterMaxEdge = 480;
const int kVideoPosterJpegQuality = 70;

/// Best-effort JPEG poster bytes from a local (usually transcoded) video file.
///
/// Returns `null` on any failure — video upload must not depend on the poster.
typedef VideoPosterCaptureFn = Future<Uint8List?> Function(String videoPath);

/// Cloud [MediaStorage]: images compress to JPEG ≤ 10 MB via `putData`; videos
/// transcode to 720p H.264/AAC MP4 ≤ 50 MB via `putFile`.
///
/// ## Pass-2 obligation (interface seam)
///
/// [putBytes] / [putFile] return [Future] and **throw** typed [Failure]s (and
/// may throw Firebase/plugin errors). They do **not** return `Either`. Pass 2
/// send orchestration **must** wrap every call in `guard(...)` (or equivalent
/// try → `Left(Failure)`). An unguarded call will throw raw and crash the
/// send flow.
///
/// ## Pass 3 — [resolveUri]
///
/// Returns `https://...` via [Reference.getDownloadURL]. Throws on invalid
/// keys / Firebase errors (same Future-throws convention as [putBytes]; the
/// port is not `Either`) — but **only typed [Failure]s**: every caught error
/// goes through `mapException`, so `object-not-found` →
/// `MediaNotFoundFailure`, `unauthorized` / `unauthenticated` →
/// `PermissionDeniedFailure`, `retry-limit-exceeded` → [NetworkFailure], the
/// Dart-side timeout → [NetworkFailure], anything else → `UnknownFailure`.
/// Widgets branch on the [Failure] type for the broken-media state (B-b).
///
/// In-flight / completed download-URL futures are memoized per Storage path for
/// the session so chat rebuilds share one `getDownloadURL` call. Failed
/// futures are evicted so a later retry can succeed. [resolveTimeout] (see
/// [kFirebaseMediaResolveTimeout]) is a Dart-side backstop if the native
/// layer never returns — not the expected terminator; that is
/// `kFirebaseStorageMaxOperationRetry` (15s native retry budget). The two
/// must not be set equal.
///
/// Download URLs carry rotating auth tokens — render caches **must** key on
/// the stable Storage path (`bases/{baseId}/media/{uuid}.jpg|.mp4`), not the URL.
///
/// ## Scope
///
/// - [putBytes]: image compress + upload.
/// - [putFile]: video transcode + upload (images may also use file upload).
/// - [resolveUri]: download URL for render.
/// - [delete] stays [UnimplementedError] permanently — Storage ADR denies
///   client deletes; not deferred to a later pass.
///
/// **HEIC / iOS:** upload + render unverified until iOS build day.
class FirebaseMediaStorage extends RemoteMediaStorage {
  FirebaseMediaStorage({
    FirebaseStorage? storage,
    JpegCompressFn? compressJpeg,
    StoragePutFn? putObject,
    StoragePutFileFn? putFileObject,
    StorageGetDownloadUrlFn? getDownloadUrl,
    VideoTranscodeFn? transcodeVideo,
    VideoPosterCaptureFn? captureVideoPoster,
    this.maxBytes = MediaConstraints.imageMaxBytesDefault,
    this.maxEdge = 1920,
    this.initialQuality = 80,
    this.resolveTimeout = kFirebaseMediaResolveTimeout,
    this.videoUploadTimeout = kFirebaseMediaVideoUploadTimeout,
  })  : _compressJpeg = compressJpeg ?? _defaultCompressJpeg,
        // Defaults close over [storage] and only touch FirebaseStorage.instance
        // when invoked — so unit tests that stub put/get never need Firebase.
        _putObject = putObject ?? _defaultPutObject(storage),
        _putFileObject = putFileObject ?? _defaultPutFileObject(storage),
        _getDownloadUrl = getDownloadUrl ?? _defaultGetDownloadUrl(storage),
        _transcodeVideo = transcodeVideo ??
            ((path, {control}) =>
                const VideoTranscoder().compressToMp4(path, control: control)),
        _captureVideoPoster =
            captureVideoPoster ?? _defaultCaptureVideoPoster;

  final JpegCompressFn _compressJpeg;
  final StoragePutFn _putObject;
  final StoragePutFileFn _putFileObject;
  final StorageGetDownloadUrlFn _getDownloadUrl;
  final VideoTranscodeFn _transcodeVideo;
  final VideoPosterCaptureFn _captureVideoPoster;

  /// Session memo of path → in-flight/completed download URL future.
  final Map<String, Future<String>> _downloadUrlByPath = {};

  /// Post-compression ceiling for images (matches `storage.rules` + constraints).
  final int maxBytes;

  /// Long-edge cap for `flutter_image_compress` (keeps aspect ratio).
  final int maxEdge;

  /// First quality attempt before the ladder.
  final int initialQuality;

  /// Dart-side await cap for [getDownloadURL] so a hung native RPC cannot
  /// leave tiles spinning. See [kFirebaseMediaResolveTimeout]. Ordered after
  /// `kFirebaseStorageMaxOperationRetry` on purpose — must not be set equal.
  final Duration resolveTimeout;

  /// Dart-side await cap for video [putFile]. See [kFirebaseMediaVideoUploadTimeout].
  final Duration videoUploadTimeout;

  static const _qualityLadder = [80, 70, 55, 40, 25];

  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  }) async {
    if (_isVideoMime(mimeType) || _keyLooksLikeVideo(key)) {
      throw const MediaUnsupportedFailure(
        kVideoPrepareFailureMessage,
        'Videos must upload via putFile (transcode + file upload).',
      );
    }
    final cloudPath = cloudStoragePathFromKey(key);
    final source = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

    final jpeg = await _compressToJpegUnderCap(source);
    await _putObject(
      path: cloudPath,
      bytes: jpeg,
      contentType: 'image/jpeg',
      control: control,
    );
    return cloudPath;
  }

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  }) async {
    if (_isVideoMime(mimeType) || _keyLooksLikeVideo(key)) {
      return _putVideoFile(key: key, filePath: filePath, control: control);
    }
    // Image file path: read + existing JPEG pipeline (tests / rare callers).
    final bytes = await File(filePath).readAsBytes();
    return putBytes(
      key: key,
      bytes: bytes,
      mimeType: mimeType,
      control: control,
    );
  }

  Future<String> _putVideoFile({
    required String key,
    required String filePath,
    MediaUploadControl? control,
  }) async {
    final cloudPath = cloudStoragePathFromKey(key);
    String? compressedPath;
    String? posterTempPath;
    try {
      final prepareControl = control == null
          ? null
          : MediaUploadControl(
              parent: control,
              mapFraction: (p) => p * kVideoPrepareProgressShare,
            );
      compressedPath = await _transcodeVideo(
        filePath,
        control: prepareControl,
      );
      if (control?.isCancelled ?? false) {
        throw const NetworkFailure('Upload cancelled.');
      }
      posterTempPath = await _tryUploadPoster(
        videoCloudPath: cloudPath,
        compressedVideoPath: compressedPath,
        control: control,
      );
      if (control?.isCancelled ?? false) {
        throw const NetworkFailure('Upload cancelled.');
      }
      final stepControl = control ?? MediaUploadControl();
      final uploadControl = MediaUploadControl(
        parent: stepControl,
        mapFraction: (p) =>
            kVideoPrepareProgressShare + p * (1 - kVideoPrepareProgressShare),
      );
      await _putFileObject(
        path: cloudPath,
        filePath: compressedPath,
        contentType: 'video/mp4',
        control: uploadControl,
      ).timeout(
        videoUploadTimeout,
        onTimeout: () async {
          await stepControl.stopRunningStep();
          throw const NetworkFailure(
            'Timed out uploading video.',
          );
        },
      );
      return cloudPath;
    } finally {
      await _deleteTempQuietly(compressedPath);
      await _deleteTempQuietly(posterTempPath);
    }
  }

  /// Best-effort poster: capture → JPEG ≤ 1 MB → upload **before** the video.
  /// Failures are logged; returns a temp path to delete in [finally], or null.
  Future<String?> _tryUploadPoster({
    required String videoCloudPath,
    required String compressedVideoPath,
    MediaUploadControl? control,
  }) async {
    String? posterTempPath;
    try {
      final posterCloudPath = posterPathFor(videoCloudPath);
      final raw = await _captureVideoPoster(compressedVideoPath);
      if (raw == null || raw.isEmpty) {
        developer.log(
          'FirebaseMediaStorage: video poster capture returned empty',
          name: 'media',
        );
        return null;
      }
      final jpeg = await _compressJpeg(
        raw,
        quality: kVideoPosterJpegQuality,
        maxEdge: kVideoPosterMaxEdge,
      );
      if (control?.isCancelled ?? false) return posterTempPath;
      if (jpeg == null || jpeg.isEmpty) {
        developer.log(
          'FirebaseMediaStorage: video poster JPEG encode failed',
          name: 'media',
        );
        return null;
      }
      if (jpeg.length > kVideoPosterMaxBytes) {
        developer.log(
          'FirebaseMediaStorage: video poster exceeds 1 MB '
          '(${jpeg.length} bytes); skipping',
          name: 'media',
        );
        return null;
      }
      posterTempPath =
          '${Directory.systemTemp.path}/mb_poster_${DateTime.now().microsecondsSinceEpoch}.jpg';
      await File(posterTempPath).writeAsBytes(jpeg, flush: true);
      final posterControl = control == null
          ? null
          : MediaUploadControl(
              parent: control,
              reportProgress: false,
            );
      await _putObject(
        path: posterCloudPath,
        bytes: jpeg,
        contentType: 'image/jpeg',
        control: posterControl,
      );
      return posterTempPath;
    } catch (e, st) {
      developer.log(
        'FirebaseMediaStorage: video poster skipped — $e',
        name: 'media',
        stackTrace: st,
      );
      return posterTempPath;
    }
  }

  static Future<void> _deleteTempQuietly(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  @override
  Future<String> resolveUri(String key) {
    // Poster siblings are resolve-only; message writers still use
    // cloudStoragePathFromKey (rejects .poster.jpg).
    final path = cloudPathForResolve(key);
    final existing = _downloadUrlByPath[path];
    if (existing != null) return existing;

    final future = _resolveDownloadUrl(path);
    _downloadUrlByPath[path] = future;
    return future;
  }

  Future<String> _resolveDownloadUrl(String path) async {
    try {
      return await _getDownloadUrl(path).timeout(
        resolveTimeout,
        onTimeout: () => throw const NetworkFailure(
          'Timed out resolving media download URL.',
        ),
      );
    } catch (e) {
      // Evict so a later attempt (e.g. after auth settles) can retry.
      _downloadUrlByPath.remove(path);
      // Port contract: throws, but only typed Failures. A raw
      // FirebaseException (object-not-found, unauthorized, …) becomes its
      // domain Failure here so MediaTile can vary the broken state and
      // nothing above the widget ever sees a plugin type.
      throw mapException(e);
    }
  }

  @override
  Future<void> delete(String key) {
    // Permanent: Storage rules deny client deletes (ADR). Admin/CF cleanup later.
    throw UnimplementedError(
      'FirebaseMediaStorage.delete is not supported; '
      'Storage ADR denies client deletes.',
    );
  }

  Future<Uint8List> _compressToJpegUnderCap(Uint8List source) async {
    final qualities = <int>[
      initialQuality,
      for (final q in _qualityLadder)
        if (q != initialQuality) q,
    ];

    Uint8List? last;
    for (final quality in qualities) {
      final compressed = await _compressJpeg(
        source,
        quality: quality,
        maxEdge: maxEdge,
      );
      if (compressed == null || compressed.isEmpty) {
        throw const MediaUnsupportedFailure(
          "That photo couldn't be saved.",
          'Could not encode image as JPEG for upload.',
        );
      }
      last = compressed;
      if (compressed.length <= maxBytes) {
        return compressed;
      }
    }

    throw MediaTooLargeFailure(
      'That file is too big.',
      'Compressed image exceeds the ${maxBytes ~/ (1024 * 1024)} MB upload cap '
          '(${last?.length ?? 0} bytes).',
    );
  }

  static bool _isVideoMime(String mimeType) =>
      mimeType.toLowerCase().startsWith('video/');

  static bool _keyLooksLikeVideo(String key) {
    final lower = key.toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.webm');
  }
}

Future<Uint8List?> _defaultCompressJpeg(
  Uint8List bytes, {
  required int quality,
  required int maxEdge,
}) async {
  final out = await FlutterImageCompress.compressWithList(
    bytes,
    quality: quality,
    minWidth: maxEdge,
    minHeight: maxEdge,
    format: CompressFormat.jpeg,
  );
  if (out.isEmpty) return null;
  return Uint8List.fromList(out);
}

/// Default poster capture: [VideoCompressor.getThumbnail] (~480px long side).
Future<Uint8List?> _defaultCaptureVideoPoster(String videoPath) async {
  try {
    return await VideoCompressor.getThumbnail(
      videoPath,
      quality: kVideoPosterJpegQuality,
      maxSide: kVideoPosterMaxEdge,
    );
  } catch (e, st) {
    developer.log(
      'FirebaseMediaStorage: getThumbnail failed — $e',
      name: 'media',
      stackTrace: st,
    );
    return null;
  }
}

/// Awaits [done] while reporting [fractions] on [control].
///
/// Stream errors are ignored: awaiting [done] already surfaces the failure.
/// The subscription is cancelled in `finally`. [stop] cancels the running
/// upload.
Future<void> awaitUploadWithProgress({
  required Future<void> done,
  required Stream<double> fractions,
  required Future<void> Function() stop,
  MediaUploadControl? control,
}) async {
  final sub = fractions.listen(
    (fraction) {
      control?.report(fraction, MediaUploadPhase.uploading);
    },
    onError: (_) {},
  );
  control?.attachStop(stop);
  try {
    await done;
  } finally {
    await sub.cancel();
    control?.clearStop();
  }
}

Stream<double> _fractionsFromSnapshots(Stream<TaskSnapshot> snapshots) {
  return snapshots
      .where((snap) => snap.totalBytes > 0)
      .map((snap) => snap.bytesTransferred / snap.totalBytes);
}

StoragePutFn _defaultPutObject(FirebaseStorage? storage) {
  return ({
    required String path,
    required Uint8List bytes,
    required String contentType,
    MediaUploadControl? control,
  }) async {
    final task = (storage ?? FirebaseStorage.instance).ref(path).putData(
          bytes,
          SettableMetadata(contentType: contentType),
        );
    await awaitUploadWithProgress(
      done: task.then((_) {}),
      fractions: _fractionsFromSnapshots(task.snapshotEvents),
      stop: () async {
        await task.cancel();
      },
      control: control,
    );
  };
}

StoragePutFileFn _defaultPutFileObject(FirebaseStorage? storage) {
  return ({
    required String path,
    required String filePath,
    required String contentType,
    MediaUploadControl? control,
  }) async {
    final task = (storage ?? FirebaseStorage.instance).ref(path).putFile(
          File(filePath),
          SettableMetadata(contentType: contentType),
        );
    await awaitUploadWithProgress(
      done: task.then((_) {}),
      fractions: _fractionsFromSnapshots(task.snapshotEvents),
      stop: () async {
        await task.cancel();
      },
      control: control,
    );
  };
}

StorageGetDownloadUrlFn _defaultGetDownloadUrl(FirebaseStorage? storage) {
  return (path) =>
      (storage ?? FirebaseStorage.instance).ref(path).getDownloadURL();
}
