import 'dart:async';
import 'dart:io';

import 'package:video_compress_next/video_compress_next.dart';

import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_constraints.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

/// Chat-video compress options — single source of truth for Part 1 upload.
const CompressOptions kChatVideoCompressOptions = CompressOptions(
  maxShortSide: 720,
  videoBitrate: 2000000,
  codec: VideoCodec.h264,
  includeAudio: true,
);

/// User-facing copy when compress fails or the result exceeds the byte cap.
const String kVideoPrepareFailureMessage = "Couldn't prepare that video.";

/// Compresses a local video file to 720p H.264/AAC MP4 for chat upload.
///
/// Returns the absolute path of the compressed file. Callers **must** delete
/// that file after the upload attempt (success or failure). Throws a typed
/// [Failure] — never returns an oversize or unprepared path for upload.
///
/// Plugin types stay in `media/data` only.
class VideoTranscoder {
  const VideoTranscoder();

  /// Runs [VideoCompressor.compress] with [kChatVideoCompressOptions].
  ///
  /// When [control] is set, reports [CompressTask.progress] as
  /// [MediaUploadPhase.preparing]. The progress subscription is cancelled
  /// when the task ends.
  Future<String> compressToMp4(
    String inputPath, {
    MediaUploadControl? control,
  }) async {
    late final VideoInfo info;
    StreamSubscription<double>? progressSub;
    try {
      final task = VideoCompressor.compress(
        inputPath,
        options: kChatVideoCompressOptions,
      );
      if (control != null) {
        control.attachStop(() async {
          await task.cancel();
        });
        progressSub = task.progress.listen(
          (fraction) {
            control.report(fraction, MediaUploadPhase.preparing);
          },
          onError: (_) {},
        );
      }
      info = await task.result;
    } on VideoCompressException catch (e) {
      throw MediaUnsupportedFailure(
        kVideoPrepareFailureMessage,
        e.toString(),
      );
    } catch (e) {
      throw MediaUnsupportedFailure(
        kVideoPrepareFailureMessage,
        e.toString(),
      );
    } finally {
      await progressSub?.cancel();
      control?.clearStop();
    }

    final outPath = info.path;
    if (outPath.isEmpty) {
      throw const MediaUnsupportedFailure(kVideoPrepareFailureMessage);
    }

    final size = info.fileSize > 0
        ? info.fileSize
        : await File(outPath).length();
    if (size > MediaConstraints.videoMaxBytesDefault) {
      await _tryDelete(outPath);
      throw MediaUnsupportedFailure(
        kVideoPrepareFailureMessage,
        'Compressed video exceeds '
        '${MediaConstraints.videoMaxBytesDefault} bytes ($size).',
      );
    }
    return outPath;
  }

  static Future<void> _tryDelete(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}

/// Injectable hook for [FirebaseMediaStorage] tests.
typedef VideoTranscodeFn = Future<String> Function(
  String inputPath, {
  MediaUploadControl? control,
});

/// Duration probe backed by [VideoCompressor.getMediaInfo] (gallery >30s).
Future<Duration?> probeVideoDurationWithCompressor(String filePath) async {
  try {
    final info = await VideoCompressor.getMediaInfo(filePath);
    return info.duration;
  } on VideoCompressException {
    return null;
  } catch (_) {
    return null;
  }
}
