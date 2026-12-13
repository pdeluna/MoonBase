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
}

MediaRef _image(String id, String key) => _media(id, MediaType.image, key);

MediaRef _media(String id, MediaType type, String key) => MediaRef(
      id: MediaId(id),
      type: type,
      storageKey: key,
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
  _Storage(this.uri);

  final String uri;

  @override
  Future<String> resolveUri(String key) async => uri;

  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
  }) =>
      throw UnimplementedError();

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
  }) =>
      throw UnimplementedError();

  @override
  String? posterKeyFor(String videoKey) => null;

  @override
  Future<void> delete(String key) async {}
}
