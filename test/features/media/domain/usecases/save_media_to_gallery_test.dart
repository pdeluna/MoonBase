import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/device_gallery.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/media/domain/usecases/save_media_to_gallery.dart';

void main() {
  late Directory temp;
  late Directory sourceDir;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('moonbase-save-');
    sourceDir = Directory.systemTemp.createTempSync('moonbase-source-');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
    if (sourceDir.existsSync()) sourceDir.deleteSync(recursive: true);
  });

  test('a file copy is saved and the temp file is deleted', () async {
    final source = File('${sourceDir.path}${Platform.pathSeparator}a.jpg')
      ..writeAsStringSync('photo');
    final gallery = _Gallery(grant: true);
    final saver = SaveMediaToGallery(
      storage: _Storage(source.uri.toString()),
      gallery: gallery,
      tempDirectory: temp,
    );

    final result = await saver.call(_image('1', 'base/a.jpg'));

    expect(result.isRight, isTrue);
    expect(gallery.images, hasLength(1));
    expect(gallery.existedAtSave, [true]);
    expect(File(gallery.images.single).existsSync(), isFalse);
    expect(source.existsSync(), isTrue);
    expect(gallery.images.single.endsWith('.jpg'), isTrue);
    expect(gallery.requests, 1);
  });

  test('a download is streamed to a temp file and then deleted', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) {
      request.response.add(const <int>[1, 2, 3, 4]);
      request.response.close();
    });
    final gallery = _Gallery(grant: true);
    final saver = SaveMediaToGallery(
      storage: _Storage('http://127.0.0.1:${server.port}/a.jpg'),
      gallery: gallery,
      tempDirectory: temp,
    );

    final result = await saver.call(_image('1', 'base/a.jpg'));

    expect(result.isRight, isTrue);
    expect(gallery.images.single.endsWith('.jpg'), isTrue);
    expect(gallery.images.single.startsWith('http'), isFalse);
    expect(File(gallery.images.single).existsSync(), isFalse);
  });

  test('a video is saved with saveVideo', () async {
    final source = File('${sourceDir.path}${Platform.pathSeparator}a.mp4')
      ..writeAsStringSync('video');
    final gallery = _Gallery(grant: true);
    final saver = SaveMediaToGallery(
      storage: _Storage(source.uri.toString()),
      gallery: gallery,
      tempDirectory: temp,
    );

    final result = await saver.call(
      _media('1', MediaType.video, 'base/a.mp4'),
    );

    expect(result.isRight, isTrue);
    expect(gallery.videos, hasLength(1));
    expect(gallery.images, isEmpty);
    expect(File(gallery.videos.single).existsSync(), isFalse);
  });

  test('permission is requested only on the first save', () async {
    final source = File('${sourceDir.path}${Platform.pathSeparator}a.jpg')
      ..writeAsStringSync('photo');
    final gallery = _Gallery(grant: true);
    final saver = SaveMediaToGallery(
      storage: _Storage(source.uri.toString()),
      gallery: gallery,
      tempDirectory: temp,
    );

    await saver.call(_image('1', 'base/a.jpg'));
    await saver.call(_image('2', 'base/b.jpg'));

    expect(gallery.requests, 1);
    expect(gallery.images, hasLength(2));
  });

  test('a denied permission saves nothing', () async {
    final gallery = _Gallery(grant: false);
    final saver = SaveMediaToGallery(
      storage: _Storage('https://example.com/a.jpg'),
      gallery: gallery,
      tempDirectory: temp,
    );

    final result = await saver.call(_image('1', 'base/a.jpg'));

    expect(result.fold((f) => f, (_) => null), isA<PermissionDeniedFailure>());
    expect(gallery.images, isEmpty);
    expect(gallery.requests, 1);
    expect(temp.listSync(), isEmpty);
  });

  test('cancel stops after the current save', () async {
    final source = File('${sourceDir.path}${Platform.pathSeparator}a.jpg')
      ..writeAsStringSync('photo');
    final gallery = _Gallery(grant: true);
    final saver = SaveMediaToGallery(
      storage: _Storage(source.uri.toString()),
      gallery: gallery,
      tempDirectory: temp,
    );
    var cancel = false;

    final result = await saver.saveAll(
      [_image('1', 'base/a.jpg'), _image('2', 'base/b.jpg')],
      isCancelled: () => cancel,
      onSaved: (saved, total) {
        expect(total, 2);
        if (saved == 1) cancel = true;
      },
    );

    expect(result.fold((_) => null, (n) => n), 1);
    expect(gallery.images, hasLength(1));
  });

  test('a photo waits 60 seconds and a video waits longer', () {
    expect(
      downloadTimeoutFor(_image('1', 'base/a.jpg')),
      const Duration(seconds: 60),
    );
    expect(
      downloadTimeoutFor(_media('1', MediaType.video, 'base/a.mp4')),
      const Duration(minutes: 5),
    );
    final small = downloadTimeoutFor(
      _media('1', MediaType.video, 'base/a.mp4', sizeBytes: 1024 * 1024),
    );
    final large = downloadTimeoutFor(
      _media('1', MediaType.video, 'base/a.mp4', sizeBytes: 20 * 1024 * 1024),
    );
    expect(small, const Duration(seconds: 62));
    expect(large, greaterThan(small));
  });

  test('a hanging download times out and the batch reports Saved N of M',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {});
    final source = File('${sourceDir.path}${Platform.pathSeparator}ok.jpg')
      ..writeAsStringSync('photo');
    final gallery = _Gallery(grant: true);
    final saver = SaveMediaToGallery(
      storage: _Storage(
        'unused',
        byKey: {
          'base/hang.jpg': 'http://127.0.0.1:${server.port}/hang.jpg',
          'base/ok.jpg': source.uri.toString(),
        },
      ),
      gallery: gallery,
      tempDirectory: temp,
      downloadTimeout: (_) => const Duration(milliseconds: 200),
    );

    final result = await saver.saveAll(
      [_image('1', 'base/hang.jpg'), _image('2', 'base/ok.jpg')],
      isCancelled: () => false,
    );

    expect(
      result.fold((failure) => failure.message, (n) => 'Saved $n of 2'),
      'Saved 1 of 2',
    );
    expect(gallery.images, hasLength(1));
  });

  test('cancel during a hanging download stops within the timeout', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var cancel = false;
    server.listen((request) {
      cancel = true;
    });
    final source = File('${sourceDir.path}${Platform.pathSeparator}ok.jpg')
      ..writeAsStringSync('photo');
    final gallery = _Gallery(grant: true);
    final saver = SaveMediaToGallery(
      storage: _Storage(
        'unused',
        byKey: {
          'base/hang.jpg': 'http://127.0.0.1:${server.port}/hang.jpg',
          'base/ok.jpg': source.uri.toString(),
        },
      ),
      gallery: gallery,
      tempDirectory: temp,
      downloadTimeout: (_) => const Duration(seconds: 30),
    );
    final started = DateTime.now();

    final result = await saver.saveAll(
      [_image('1', 'base/hang.jpg'), _image('2', 'base/ok.jpg')],
      isCancelled: () => cancel,
    );

    expect(result.fold((failure) => failure.message, (n) => 'Saved $n of 2'),
        'Saved 0 of 2');
    expect(gallery.images, isEmpty);
    expect(DateTime.now().difference(started),
        lessThan(const Duration(seconds: 5)));
  });
}

MediaRef _image(String id, String key) => _media(id, MediaType.image, key);

MediaRef _media(String id, MediaType type, String key, {int? sizeBytes}) =>
    MediaRef(
      id: MediaId(id),
      type: type,
      storageKey: key,
      sizeBytes: sizeBytes,
    );

class _Gallery implements DeviceGallery {
  _Gallery({required this.grant});

  final bool grant;
  var access = false;
  var requests = 0;
  final images = <String>[];
  final videos = <String>[];
  final existedAtSave = <bool>[];

  @override
  Future<bool> hasAccess() async => access;

  @override
  Future<bool> requestAccess() async {
    requests++;
    access = grant;
    return grant;
  }

  @override
  Future<void> saveImage(String path) async {
    images.add(path);
    existedAtSave.add(File(path).existsSync());
  }

  @override
  Future<void> saveVideo(String path) async {
    videos.add(path);
    existedAtSave.add(File(path).existsSync());
  }
}

class _Storage implements MediaStorage {
  _Storage(this.uri, {this.byKey = const {}});

  final String uri;
  final Map<String, String> byKey;

  @override
  Future<String> resolveUri(String key) async => byKey[key] ?? uri;

  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw UnimplementedError();

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw UnimplementedError();

  @override
  String? posterKeyFor(String videoKey) => null;

  @override
  Future<void> delete(String key) async {}
}
