import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';
import 'package:moonbase_skeleton/features/media/presentation/widgets/media_preview.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _StubMediaStorage implements MediaStorage {
  _StubMediaStorage({
    this.resolveError,
    this.resolveFuture,
  });

  final Object? resolveError;
  final Future<String>? resolveFuture;

  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  }) async =>
      key;

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  }) async =>
      key;

  @override
  Future<String> resolveUri(String key) async {
    final pending = resolveFuture;
    if (pending != null) return pending;
    final err = resolveError;
    if (err != null) throw err;
    return 'https://example.com/clip.mp4';
  }

  @override
  String? posterKeyFor(String videoKey) => null;
  @override
  Future<void> delete(String key) async {}
}

/// Minimal platform fake so [VideoPlayerController] can initialize in tests.
class _FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> streams =
      <int, StreamController<VideoEvent>>{};
  final List<int> pauses = <int>[];
  var nextPlayerId = 0;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    final stream = StreamController<VideoEvent>();
    streams[nextPlayerId] = stream;
    stream.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        size: const Size(100, 100),
        duration: const Duration(seconds: 1),
      ),
    );
    return nextPlayerId++;
  }

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) =>
      create(options.dataSource);

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => streams[playerId]!.stream;

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {
    pauses.add(playerId);
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Widget buildView(int playerId) => const SizedBox.shrink();
}

void main() {
  const video = MediaRef(
    id: MediaId('v1'),
    type: MediaType.video,
    storageKey: 'b1/v1.mp4',
  );

  setUp(() {
    VideoPlayerPlatform.instance = _FakeVideoPlayerPlatform();
  });

  tearDown(() {
    MediaPreview.debugOnVideoControllerDisposed = null;
  });

  Future<void> openPreview(
    WidgetTester tester, {
    required MediaStorage storage,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaStorageProvider.overrideWithValue(storage),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => MediaPreview.open(context, video),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump(); // start route
    await tester.pump(const Duration(milliseconds: 50)); // finish push
  }

  testWidgets('resolve failure shows Couldn\'t play this video and Close',
      (tester) async {
    await openPreview(
      tester,
      storage: _StubMediaStorage(resolveError: Exception('gone')),
    );
    await tester.pumpAndSettle();

    expect(find.text("Couldn't play this video."), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaPreview), findsNothing);
  });

  testWidgets('while URI resolves, shows a spinner', (tester) async {
    final gate = Completer<String>();
    await openPreview(
      tester,
      storage: _StubMediaStorage(resolveFuture: gate.future),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    gate.complete('https://example.com/clip.mp4');
    await tester.pumpAndSettle();
  });

  testWidgets('closing a playing preview disposes the controller',
      (tester) async {
    var disposed = false;
    MediaPreview.debugOnVideoControllerDisposed = () => disposed = true;

    await openPreview(tester, storage: _StubMediaStorage());
    await tester.pumpAndSettle();
    expect(find.byType(MediaPreview), findsOneWidget);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();

    expect(disposed, isTrue);
  });

  testWidgets('the open page and its neighbour resolve, not the one after',
      (tester) async {
    final storage = _RecordingStorage();
    const first = MediaRef(
      id: MediaId('a'),
      type: MediaType.image,
      storageKey: 'a.jpg',
    );
    const second = MediaRef(
      id: MediaId('b'),
      type: MediaType.image,
      storageKey: 'b.jpg',
    );
    const third = MediaRef(
      id: MediaId('c'),
      type: MediaType.image,
      storageKey: 'c.jpg',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaStorageProvider.overrideWithValue(storage),
        ],
        child: const MaterialApp(
          home: MediaPreview(
            media: first,
            gallery: [first, second, third],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(storage.keys, ['a.jpg', 'b.jpg']);
  });

  testWidgets('zoom locks paging until the photo is back to normal scale',
      (tester) async {
    const first = MediaRef(
      id: MediaId('a'),
      type: MediaType.image,
      storageKey: 'a.jpg',
    );
    const second = MediaRef(
      id: MediaId('b'),
      type: MediaType.image,
      storageKey: 'b.jpg',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaStorageProvider.overrideWithValue(_RecordingStorage()),
        ],
        child: const MaterialApp(
          home: MediaPreview(
            media: first,
            gallery: [first, second],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer).first,
    );
    viewer.transformationController!.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pump();

    expect(
      tester.widget<PageView>(find.byType(PageView)).physics,
      isA<NeverScrollableScrollPhysics>(),
    );
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pump();
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      0,
    );

    viewer.transformationController!.value = Matrix4.identity();
    await tester.pump();
    expect(
      tester.widget<PageView>(find.byType(PageView)).physics,
      isA<PageScrollPhysics>(),
    );
  });

  testWidgets('swiping away from a playing video pauses it', (tester) async {
    final platform = VideoPlayerPlatform.instance as _FakeVideoPlayerPlatform;
    const first = MediaRef(
      id: MediaId('v1'),
      type: MediaType.video,
      storageKey: 'v1.mp4',
    );
    const second = MediaRef(
      id: MediaId('v2'),
      type: MediaType.video,
      storageKey: 'v2.mp4',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaStorageProvider.overrideWithValue(_StubMediaStorage()),
        ],
        child: const MaterialApp(
          home: MediaPreview(
            media: first,
            gallery: [first, second],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_circle_fill), findsOneWidget);

    await tester.tap(find.byIcon(Icons.play_circle_fill));
    await tester.pump();
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(platform.pauses, isNotEmpty);
    expect(find.byIcon(Icons.play_circle_fill), findsOneWidget);
  });
}

class _RecordingStorage extends _StubMediaStorage {
  final List<String> keys = <String>[];

  @override
  Future<String> resolveUri(String key) async {
    keys.add(key);
    return 'file:///missing/$key';
  }
}
