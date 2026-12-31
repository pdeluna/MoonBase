import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/media/data/datasources/firebase_media_storage.dart';
import 'package:moonbase_skeleton/features/media/data/firebase_storage_path.dart';
import 'package:moonbase_skeleton/features/media/data/video_transcoder.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

/// Minimal JPEG (SOI + EOI) — enough for tests that stub compression.
Uint8List _tinyJpeg() => Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]);

void main() {
  const uuid = '550e8400-e29b-41d4-a716-446655440000';
  const localKey = 'base1/$uuid.png';
  final cloudPath = storagePathFor(baseId: 'base1'.bid, uuid: uuid);
  const localVideoKey = 'base1/$uuid.mp4';
  final cloudVideoPath = storagePathFor(
    baseId: 'base1'.bid,
    uuid: uuid,
    type: MediaType.video,
  );

  group('FirebaseMediaStorage.putBytes', () {
    test('compresses, uploads with image/jpeg metadata, returns cloud path',
        () async {
      String? uploadedPath;
      String? uploadedContentType;
      Uint8List? uploadedBytes;

      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async {
          expect(quality, 80);
          expect(maxEdge, 1920);
          return _tinyJpeg();
        },
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          uploadedPath = path;
          uploadedBytes = bytes;
          uploadedContentType = contentType;
        },
      );

      final returned = await storage.putBytes(
        key: localKey,
        bytes: Uint8List.fromList(List.filled(100, 1)),
        mimeType: 'image/png',
      );

      expect(returned, cloudPath);
      expect(uploadedPath, cloudPath);
      expect(uploadedContentType, 'image/jpeg');
      expect(uploadedBytes, _tinyJpeg());
    });

    test('accepts canonical cloud key without rewrite', () async {
      String? uploadedPath;
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          uploadedPath = path;
        },
      );

      final returned = await storage.putBytes(
        key: cloudPath,
        bytes: _tinyJpeg(),
        mimeType: 'image/jpeg',
      );

      expect(returned, cloudPath);
      expect(uploadedPath, cloudPath);
    });

    test('throws ValidationFailure on unparseable key (loud, no upload)',
        () async {
      var putCalled = false;
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          putCalled = true;
        },
      );

      expect(
        () => storage.putBytes(
          key: 'base1/not-a-uuid.jpg',
          bytes: _tinyJpeg(),
          mimeType: 'image/jpeg',
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(putCalled, isFalse);
    });

    test('throws MediaUnsupportedFailure when compress returns null', () async {
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            null,
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
      );

      expect(
        () => storage.putBytes(
          key: localKey,
          bytes: _tinyJpeg(),
          mimeType: 'image/heic',
        ),
        throwsA(isA<MediaUnsupportedFailure>()),
      );
    });

    test('throws MediaTooLargeFailure when every quality stays over cap',
        () async {
      final oversized = Uint8List(100);
      final storage = FirebaseMediaStorage(
        maxBytes: 10,
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            oversized,
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
      );

      expect(
        () => storage.putBytes(
          key: localKey,
          bytes: _tinyJpeg(),
          mimeType: 'image/jpeg',
        ),
        throwsA(isA<MediaTooLargeFailure>()),
      );
    });

    test('quality ladder stops when a step fits under the cap', () async {
      final qualities = <int>[];
      final storage = FirebaseMediaStorage(
        maxBytes: 50,
        initialQuality: 80,
        compressJpeg: (bytes, {required quality, required maxEdge}) async {
          qualities.add(quality);
          if (quality > 55) {
            return Uint8List(100);
          }
          return Uint8List(20);
        },
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
      );

      await storage.putBytes(
        key: localKey,
        bytes: _tinyJpeg(),
        mimeType: 'image/jpeg',
      );

      expect(qualities, containsAll([80, 70, 55]));
      expect(qualities.last, 55);
    });
  });

  group('FirebaseMediaStorage.resolveUri', () {
    test('returns download URL for canonical cloud path', () async {
      String? requestedPath;
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
        getDownloadUrl: (path) async {
          requestedPath = path;
          return 'https://firebasestorage.googleapis.com/v0/b/x/o/'
              '${Uri.encodeComponent(path)}?token=rotating';
        },
      );

      final uri = await storage.resolveUri(cloudPath);

      expect(requestedPath, cloudPath);
      expect(uri, contains('token=rotating'));
      expect(uri, startsWith('https://'));
    });

    test('maps local staging key to cloud path before getDownloadURL',
        () async {
      String? requestedPath;
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
        getDownloadUrl: (path) async {
          requestedPath = path;
          return 'https://example.com/$path';
        },
      );

      await storage.resolveUri(localKey);

      expect(requestedPath, cloudPath);
    });

    test('throws ValidationFailure on unparseable key (no network)', () async {
      var getCalled = false;
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
        getDownloadUrl: (path) async {
          getCalled = true;
          return 'https://example.com';
        },
      );

      expect(
        () => storage.resolveUri('base1/not-a-uuid.jpg'),
        throwsA(isA<ValidationFailure>()),
      );
      expect(getCalled, isFalse);
    });

    test('memoizes getDownloadURL per path across resolveUri calls', () async {
      var getCalls = 0;
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
        getDownloadUrl: (path) async {
          getCalls++;
          return 'https://example.com/$path';
        },
      );

      final a = storage.resolveUri(cloudPath);
      final b = storage.resolveUri(cloudPath);
      expect(identical(a, b), isTrue);
      expect(await a, 'https://example.com/$cloudPath');
      expect(await b, 'https://example.com/$cloudPath');
      expect(getCalls, 1);
    });

    test('timeout throws NetworkFailure and allows retry', () async {
      var getCalls = 0;
      final storage = FirebaseMediaStorage(
        resolveTimeout: const Duration(milliseconds: 20),
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
        getDownloadUrl: (path) async {
          getCalls++;
          if (getCalls == 1) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return 'https://example.com/late';
          }
          return 'https://example.com/ok';
        },
      );

      await expectLater(
        storage.resolveUri(cloudPath),
        throwsA(isA<NetworkFailure>()),
      );
      expect(await storage.resolveUri(cloudPath), 'https://example.com/ok');
      expect(getCalls, 2);
    });

    group('FirebaseException → typed Failure (B-b)', () {
      FirebaseMediaStorage throwing(Object error) => FirebaseMediaStorage(
            compressJpeg: (bytes, {required quality, required maxEdge}) async =>
                _tinyJpeg(),
            putObject: ({
              required path,
              required bytes,
              required contentType,
              MediaUploadControl? control,
            }) async {},
            getDownloadUrl: (path) async => throw error,
          );

      FirebaseException storageError(String code) => FirebaseException(
            plugin: 'firebase_storage',
            code: code,
            message: 'sdk: $code',
          );

      test('object-not-found → MediaNotFoundFailure', () async {
        await expectLater(
          throwing(storageError('object-not-found')).resolveUri(cloudPath),
          throwsA(isA<MediaNotFoundFailure>()),
        );
      });

      test('unauthorized → PermissionDeniedFailure', () async {
        await expectLater(
          throwing(storageError('unauthorized')).resolveUri(cloudPath),
          throwsA(isA<PermissionDeniedFailure>()),
        );
      });

      test('unauthenticated → PermissionDeniedFailure', () async {
        await expectLater(
          throwing(storageError('unauthenticated')).resolveUri(cloudPath),
          throwsA(isA<PermissionDeniedFailure>()),
        );
      });

      test('retry-limit-exceeded → NetworkFailure', () async {
        await expectLater(
          throwing(storageError('retry-limit-exceeded')).resolveUri(cloudPath),
          throwsA(isA<NetworkFailure>()),
        );
      });

      test(
          'unknown Storage code → UnknownFailure, never a raw FirebaseException',
          () async {
        await expectLater(
          throwing(storageError('quota-exceeded')).resolveUri(cloudPath),
          throwsA(
            allOf(isA<UnknownFailure>(), isNot(isA<FirebaseException>())),
          ),
        );
      });

      test('non-Firebase error is still a typed Failure', () async {
        await expectLater(
          throwing(StateError('boom')).resolveUri(cloudPath),
          throwsA(isA<Failure>()),
        );
      });

      test('typed failure evicts the memo so a retry re-requests', () async {
        var calls = 0;
        final storage = FirebaseMediaStorage(
          compressJpeg: (bytes, {required quality, required maxEdge}) async =>
              _tinyJpeg(),
          putObject: ({
            required path,
            required bytes,
            required contentType,
            MediaUploadControl? control,
          }) async {},
          getDownloadUrl: (path) async {
            calls++;
            if (calls == 1) throw storageError('object-not-found');
            return 'https://example.com/$path';
          },
        );

        await expectLater(
          storage.resolveUri(cloudPath),
          throwsA(isA<MediaNotFoundFailure>()),
        );
        expect(await storage.resolveUri(cloudPath),
            'https://example.com/$cloudPath');
        expect(calls, 2);
      });
    });
  });

  group('FirebaseMediaStorage stubs', () {
    test('delete is UnimplementedError permanently (Storage delete ADR)', () {
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
      );
      expect(
        () => storage.delete(cloudPath),
        throwsA(isA<UnimplementedError>()),
      );
    });
  });

  group('FirebaseMediaStorage.putFile (video)', () {
    late Directory tempDir;
    late File staged;
    late File compressed;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mb_video_put_');
      staged = File('${tempDir.path}/staged.mp4')
        ..writeAsBytesSync(const [1, 2, 3]);
      compressed = File('${tempDir.path}/compressed.mp4')
        ..writeAsBytesSync(const [9, 9, 9]);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('transcodes, putFiles video/mp4, deletes temp, returns cloud path',
        () async {
      String? uploadedPath;
      String? uploadedFile;
      String? uploadedContentType;
      var transcodeCalls = 0;

      final storage = FirebaseMediaStorage(
        transcodeVideo: (input, {MediaUploadControl? control}) async {
          transcodeCalls++;
          expect(input, staged.path);
          return compressed.path;
        },
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          uploadedPath = path;
          uploadedFile = filePath;
          uploadedContentType = contentType;
        },
      );

      final returned = await storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
      );

      expect(returned, cloudVideoPath);
      expect(uploadedPath, cloudVideoPath);
      expect(uploadedFile, compressed.path);
      expect(uploadedContentType, 'video/mp4');
      expect(transcodeCalls, 1);
      expect(compressed.existsSync(), isFalse);
      expect(staged.existsSync(), isTrue);
    });

    test('uploads poster before video to derived path as image/jpeg', () async {
      final puts = <({String path, String contentType, bool isFile})>[];
      File? posterTempSeen;

      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async {
          expect(quality, kVideoPosterJpegQuality);
          expect(maxEdge, kVideoPosterMaxEdge);
          return _tinyJpeg();
        },
        transcodeVideo: (_, {MediaUploadControl? control}) async => compressed.path,
        captureVideoPoster: (_) async => Uint8List.fromList([1, 2, 3, 4]),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          puts.add((path: path, contentType: contentType, isFile: false));
        },
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          // Poster temp should still exist when the video put starts.
          final temps = Directory.systemTemp
              .listSync()
              .whereType<File>()
              .where((f) => f.path.contains('mb_poster_'));
          posterTempSeen = temps.isEmpty ? null : temps.first;
          puts.add((path: path, contentType: contentType, isFile: true));
        },
      );

      await storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
      );

      expect(puts, hasLength(2));
      expect(puts[0].path, posterPathFor(cloudVideoPath));
      expect(puts[0].contentType, 'image/jpeg');
      expect(puts[0].isFile, isFalse);
      expect(puts[1].path, cloudVideoPath);
      expect(puts[1].contentType, 'video/mp4');
      expect(puts[1].isFile, isTrue);
      expect(compressed.existsSync(), isFalse);
      // Poster temp cleaned in finally (may already be gone).
      if (posterTempSeen != null) {
        expect(posterTempSeen!.existsSync(), isFalse);
      }
    });

    test('poster capture throw still uploads the video', () async {
      var videoPut = false;
      final storage = FirebaseMediaStorage(
        transcodeVideo: (_, {MediaUploadControl? control}) async => compressed.path,
        captureVideoPoster: (_) async {
          throw StateError('poster boom');
        },
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          fail('poster putObject must not run');
        },
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          videoPut = true;
          expect(path, cloudVideoPath);
        },
      );

      final returned = await storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
      );
      expect(returned, cloudVideoPath);
      expect(videoPut, isTrue);
      expect(compressed.existsSync(), isFalse);
    });

    test('poster upload failure still uploads the video', () async {
      var videoPut = false;
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        transcodeVideo: (_, {MediaUploadControl? control}) async => compressed.path,
        captureVideoPoster: (_) async => Uint8List.fromList([9, 9]),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          throw const NetworkFailure('poster upload failed');
        },
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          videoPut = true;
          expect(path, cloudVideoPath);
        },
      );

      final returned = await storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
      );
      expect(returned, cloudVideoPath);
      expect(videoPut, isTrue);
      expect(compressed.existsSync(), isFalse);
    });

    test('deletes temp after upload failure', () async {
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        transcodeVideo: (_, {MediaUploadControl? control}) async => compressed.path,
        captureVideoPoster: (_) async => Uint8List.fromList([1]),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          throw const NetworkFailure('upload failed');
        },
      );

      await expectLater(
        () => storage.putFile(
          key: localVideoKey,
          filePath: staged.path,
          mimeType: 'video/mp4',
        ),
        throwsA(isA<NetworkFailure>()),
      );
      expect(compressed.existsSync(), isFalse);
      expect(staged.existsSync(), isTrue);
      final leftoverPosters = Directory.systemTemp
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('mb_poster_'));
      expect(leftoverPosters, isEmpty);
    });

    test('maps transcoder Failure through without uploading', () async {
      var putCalled = false;
      final storage = FirebaseMediaStorage(
        transcodeVideo: (_, {MediaUploadControl? control}) async {
          throw const MediaUnsupportedFailure(kVideoPrepareFailureMessage);
        },
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          putCalled = true;
        },
      );

      await expectLater(
        () => storage.putFile(
          key: localVideoKey,
          filePath: staged.path,
          mimeType: 'video/mp4',
        ),
        throwsA(
          isA<MediaUnsupportedFailure>().having(
            (f) => f.message,
            'message',
            kVideoPrepareFailureMessage,
          ),
        ),
      );
      expect(putCalled, isFalse);
    });

    test('putBytes rejects video mime', () async {
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {},
      );

      expect(
        () => storage.putBytes(
          key: localVideoKey,
          bytes: const [1],
          mimeType: 'video/mp4',
        ),
        throwsA(isA<MediaUnsupportedFailure>()),
      );
    });
  });

  group('upload progress', () {
    test('photo reports fractions from the put closure, never backwards',
        () async {
      final seen = <MediaUploadProgress>[];
      final control = MediaUploadControl(onProgress: seen.add);
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          control?.report(0.25, MediaUploadPhase.uploading);
          control?.report(0.80, MediaUploadPhase.uploading);
          control?.report(0.40, MediaUploadPhase.uploading);
        },
      );

      await storage.putBytes(
        key: localKey,
        bytes: Uint8List.fromList(List.filled(100, 1)),
        mimeType: 'image/png',
        control: control,
      );

      expect(seen.map((p) => p.fraction).toList(), [0.25, 0.80]);
      expect(seen.every((p) => p.phase == MediaUploadPhase.uploading), isTrue);
    });

    test('video uses 0.4 prepare share and reports a phase change at 40%',
        () async {
      final dir = await Directory.systemTemp.createTemp('mb_progress_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final staged = File('${dir.path}/in.mp4')..writeAsBytesSync(const [1]);
      final compressed = File('${dir.path}/out.mp4')
        ..writeAsBytesSync(const [2]);

      final seen = <MediaUploadProgress>[];
      final control = MediaUploadControl(onProgress: seen.add);

      final storage = FirebaseMediaStorage(
        transcodeVideo: (_, {MediaUploadControl? control}) async {
          control?.report(1, MediaUploadPhase.preparing);
          return compressed.path;
        },
        captureVideoPoster: (_) async => Uint8List.fromList([1, 2, 3, 4]),
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          control?.report(1, MediaUploadPhase.uploading);
        },
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          control?.report(0, MediaUploadPhase.uploading);
          control?.report(0.5, MediaUploadPhase.uploading);
        },
      );

      await storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
        control: control,
      );

      expect(seen.map((p) => (p.phase, (p.fraction * 100).floor())).toList(), [
        (MediaUploadPhase.preparing, 40),
        (MediaUploadPhase.uploading, 40),
        (MediaUploadPhase.uploading, 70),
      ]);
    });
  });

  group('awaitUploadWithProgress', () {
    test('reports fractions in order and cancels on success', () async {
      final seen = <double>[];
      final control = MediaUploadControl(
        onProgress: (p) => seen.add(p.fraction),
      );
      var cancelled = 0;
      final fractions = StreamController<double>(
        sync: true,
        onCancel: () => cancelled++,
      );
      final done = Completer<void>();

      final pending = awaitUploadWithProgress(
        done: done.future,
        fractions: fractions.stream,
        stop: () async {},
        control: control,
      );
      fractions
        ..add(0.2)
        ..add(0.9)
        ..addError(StateError('snapshot'));
      done.complete();
      await pending;
      await fractions.close();

      expect(seen, [0.2, 0.9]);
      expect(cancelled, 1);
    });

    test('attaches stop, runs it on cancel, and clears it after', () async {
      var stopped = 0;
      final control = MediaUploadControl();
      final done = Completer<void>();
      final fractions = StreamController<double>();
      final pending = awaitUploadWithProgress(
        done: done.future,
        fractions: fractions.stream,
        stop: () async {
          stopped++;
          if (!done.isCompleted) {
            done.completeError(const NetworkFailure('canceled'));
          }
        },
        control: control,
      );
      await Future<void>.delayed(Duration.zero);
      control.cancel();
      await expectLater(pending, throwsA(isA<NetworkFailure>()));
      expect(stopped, 1);
      await control.stopRunningStep();
      expect(stopped, 1);
      await fractions.close();
    });

    test('cancels the subscription when done fails', () async {
      var cancelled = 0;
      final fractions = StreamController<double>(
        sync: true,
        onCancel: () => cancelled++,
      );
      await expectLater(
        awaitUploadWithProgress(
          done: Future<void>.error(const NetworkFailure('upload failed')),
          fractions: fractions.stream,
          stop: () async {},
          control: MediaUploadControl(),
        ),
        throwsA(isA<NetworkFailure>()),
      );
      expect(cancelled, 1);
      await fractions.close();
    });
  });

  group('cancel and timeout', () {
    late Directory tempDir;
    late File staged;
    late File compressed;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mb_video_cancel_');
      staged = File('${tempDir.path}/staged.mp4')
        ..writeAsBytesSync(const [1, 2, 3]);
      compressed = File('${tempDir.path}/compressed.mp4')
        ..writeAsBytesSync(const [9, 9, 9]);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<void> hangUntilStopped(MediaUploadControl? control) async {
      final hang = Completer<void>();
      control!.attachStop(() async {
        if (!hang.isCompleted) {
          hang.completeError(const NetworkFailure('canceled'));
        }
      });
      try {
        await hang.future;
      } finally {
        control.clearStop();
      }
    }

    test('cancel during compression deletes temps and skips upload', () async {
      var uploaded = false;
      final started = Completer<void>();
      final hang = Completer<String>();
      final control = MediaUploadControl();
      final storage = FirebaseMediaStorage(
        transcodeVideo: (_, {MediaUploadControl? control}) async {
          control!.attachStop(() async {
            if (!hang.isCompleted) {
              hang.completeError(
                const MediaUnsupportedFailure(kVideoPrepareFailureMessage),
              );
            }
          });
          started.complete();
          try {
            return await hang.future;
          } finally {
            control.clearStop();
          }
        },
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          uploaded = true;
        },
      );

      final pending = storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
        control: control,
      );
      await started.future;
      control.cancel();
      await expectLater(pending, throwsA(isA<Failure>()));
      expect(uploaded, isFalse);
    });

    test('cancel during upload deletes temps', () async {
      final started = Completer<void>();
      final control = MediaUploadControl();
      final storage = FirebaseMediaStorage(
        transcodeVideo: (_, {MediaUploadControl? control}) async =>
            compressed.path,
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          started.complete();
          await hangUntilStopped(control);
        },
      );

      final pending = storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
        control: control,
      );
      await started.future;
      control.cancel();
      await expectLater(pending, throwsA(isA<NetworkFailure>()));
      expect(compressed.existsSync(), isFalse);
    });

    test('cancel between compression and upload skips the video put',
        () async {
      var uploaded = false;
      final control = MediaUploadControl();
      final storage = FirebaseMediaStorage(
        transcodeVideo: (_, {MediaUploadControl? control}) async {
          control!.cancel();
          return compressed.path;
        },
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          uploaded = true;
        },
      );

      await expectLater(
        () => storage.putFile(
          key: localVideoKey,
          filePath: staged.path,
          mimeType: 'video/mp4',
          control: control,
        ),
        throwsA(isA<NetworkFailure>()),
      );
      expect(uploaded, isFalse);
      expect(compressed.existsSync(), isFalse);
    });

    test('cancel after the upload finished leaves the put successful',
        () async {
      final control = MediaUploadControl();
      final storage = FirebaseMediaStorage(
        transcodeVideo: (_, {MediaUploadControl? control}) async =>
            compressed.path,
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {},
      );

      final returned = await storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
        control: control,
      );
      control.cancel();
      expect(returned, cloudVideoPath);
    });

    test('cancel during the poster upload never starts the video put',
        () async {
      var videoPut = false;
      final started = Completer<void>();
      final control = MediaUploadControl();
      final storage = FirebaseMediaStorage(
        compressJpeg: (bytes, {required quality, required maxEdge}) async =>
            _tinyJpeg(),
        transcodeVideo: (_, {MediaUploadControl? control}) async =>
            compressed.path,
        captureVideoPoster: (_) async => Uint8List.fromList([1, 2, 3, 4]),
        putObject: ({
          required path,
          required bytes,
          required contentType,
          MediaUploadControl? control,
        }) async {
          started.complete();
          await hangUntilStopped(control);
        },
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          videoPut = true;
        },
      );

      final pending = storage.putFile(
        key: localVideoKey,
        filePath: staged.path,
        mimeType: 'video/mp4',
        control: control,
      );
      await started.future;
      control.cancel();
      await expectLater(pending, throwsA(isA<NetworkFailure>()));
      expect(videoPut, isFalse);
      expect(compressed.existsSync(), isFalse);
    });

    test('timeout stops the task and surfaces NetworkFailure', () async {
      var stopped = 0;
      final hang = Completer<void>();
      final storage = FirebaseMediaStorage(
        videoUploadTimeout: const Duration(milliseconds: 20),
        transcodeVideo: (_, {MediaUploadControl? control}) async =>
            compressed.path,
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          control!.attachStop(() async {
            stopped++;
            if (!hang.isCompleted) hang.complete();
          });
          try {
            await hang.future;
          } finally {
            control.clearStop();
          }
        },
      );

      await expectLater(
        () => storage.putFile(
          key: localVideoKey,
          filePath: staged.path,
          mimeType: 'video/mp4',
          control: MediaUploadControl(),
        ),
        throwsA(
          isA<NetworkFailure>().having(
            (f) => f.message,
            'message',
            'Timed out uploading video.',
          ),
        ),
      );
      expect(stopped, 1);
    });

    test('timeout stops the task when control is null', () async {
      var stopped = 0;
      final hang = Completer<void>();
      final storage = FirebaseMediaStorage(
        videoUploadTimeout: const Duration(milliseconds: 20),
        transcodeVideo: (_, {MediaUploadControl? control}) async =>
            compressed.path,
        captureVideoPoster: (_) async => null,
        putFileObject: ({
          required path,
          required filePath,
          required contentType,
          MediaUploadControl? control,
        }) async {
          control!.attachStop(() async {
            stopped++;
            if (!hang.isCompleted) hang.complete();
          });
          try {
            await hang.future;
          } finally {
            control.clearStop();
          }
        },
      );

      await expectLater(
        () => storage.putFile(
          key: localVideoKey,
          filePath: staged.path,
          mimeType: 'video/mp4',
        ),
        throwsA(
          isA<NetworkFailure>().having(
            (f) => f.message,
            'message',
            'Timed out uploading video.',
          ),
        ),
      );
      expect(stopped, 1);
    });
  });
}
