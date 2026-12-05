import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';

/// Full-screen viewer for a single `MediaRef`.
///
/// - Images: pinch-zoom + double-tap to reset via `InteractiveViewer`.
/// - Videos: `video_player` with play/pause + scrubber; **no autoplay**.
///
/// Scheme-agnostic: delegates URI resolution to `MediaStorage.resolveUri`,
/// then dispatches to file / cached-network image or
/// `VideoPlayerController.file` / `networkUrl` based on the resolved scheme.
///
/// Network images use [CachedNetworkImage] with [cacheKey] =
/// [MediaRef.storageKey] (stable Storage path), never the tokenized download
/// URL. Resolve/download failures fall to a broken-image icon — not an
/// indefinite spinner. Video resolve/init failures show
/// "Couldn't play this video." with a close control.
///
/// The resolve [Future] is held in [State] and reused across rebuilds (same
/// anti-pattern fix as [MediaTile]). The video controller is disposed when
/// this route is popped.
class MediaPreview extends ConsumerStatefulWidget {
  const MediaPreview({super.key, required this.media});

  final MediaRef media;

  /// Test hook: fired when a video [VideoPlayerController] is disposed.
  @visibleForTesting
  static VoidCallback? debugOnVideoControllerDisposed;

  /// Convenience: push this preview as a fullscreen modal route. Kept here
  /// so callers (`MediaTile.onTap`, post detail, story viewer) don't repeat
  /// the same route boilerplate.
  static Future<void> open(BuildContext context, MediaRef media) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MediaPreview(media: media),
      ),
    );
  }

  @override
  ConsumerState<MediaPreview> createState() => _MediaPreviewState();
}

class _MediaPreviewState extends ConsumerState<MediaPreview> {
  Future<String>? _uriFuture;
  String? _boundKey;
  MediaStorage? _boundStorage;

  void _ensureUriFuture(MediaStorage storage) {
    final key = widget.media.storageKey;
    if (_uriFuture != null &&
        _boundKey == key &&
        identical(_boundStorage, storage)) {
      return;
    }
    _boundKey = key;
    _boundStorage = storage;
    _uriFuture = storage.resolveUri(key);
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(mediaStorageProvider);
    _ensureUriFuture(storage);
    final uriFuture = _uriFuture!;
    final isVideo = widget.media.type == MediaType.video;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: FutureBuilder<String>(
        future: uriFuture,
        builder: (context, snap) {
          if (snap.hasError ||
              (snap.connectionState == ConnectionState.done &&
                  snap.data == null)) {
            return isVideo
                ? const _VideoPlayError()
                : const Center(
                    child: Icon(Icons.broken_image_outlined,
                        color: Colors.white, size: 48),
                  );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          }
          final uri = snap.data!;
          switch (widget.media.type) {
            case MediaType.image:
              return _ImagePreview(
                uri: uri,
                cacheKey: widget.media.storageKey,
              );
            case MediaType.video:
              return _VideoPreview(uri: uri);
          }
        },
      ),
    );
  }
}

class _VideoPlayError extends StatelessWidget {
  const _VideoPlayError();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 48),
            const SizedBox(height: 16),
            const Text(
              "Couldn't play this video.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImagePreview extends StatelessWidget {
  const _ImagePreview({required this.uri, required this.cacheKey});

  final String uri;
  final String cacheKey;

  @override
  Widget build(BuildContext context) {
    final parsed = Uri.tryParse(uri);
    final scheme = parsed?.scheme ?? '';
    if (scheme == 'http' || scheme == 'https') {
      return InteractiveViewer(
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: CachedNetworkImage(
            imageUrl: uri,
            cacheKey: cacheKey,
            fit: BoxFit.contain,
            placeholder: (_, __) => const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
            errorWidget: (_, __, ___) => const Icon(
              Icons.broken_image_outlined,
              color: Colors.white,
              size: 48,
            ),
          ),
        ),
      );
    }

    final path = scheme == 'file' ? Uri.parse(uri).toFilePath() : uri;
    return InteractiveViewer(
      minScale: 1,
      maxScale: 5,
      child: Center(
        child: Image(
          image: FileImage(File(path)),
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Icon(
            Icons.broken_image_outlined,
            color: Colors.white,
            size: 48,
          ),
        ),
      ),
    );
  }
}

class _VideoPreview extends StatefulWidget {
  const _VideoPreview({required this.uri});

  final String uri;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  VideoPlayerController? _controller;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Future<void> _initController() async {
    VideoPlayerController? controller;
    try {
      final parsed = Uri.tryParse(widget.uri);
      final scheme = parsed?.scheme ?? '';
      controller = (scheme == 'http' || scheme == 'https')
          ? VideoPlayerController.networkUrl(Uri.parse(widget.uri))
          : VideoPlayerController.file(
              File(scheme == 'file'
                  ? Uri.parse(widget.uri).toFilePath()
                  : widget.uri),
            );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() => _controller = controller);
      // No autoplay — user taps play.
    } catch (_) {
      await controller?.dispose();
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    final c = _controller;
    if (c != null) {
      c.removeListener(_onTick);
      c.dispose();
      MediaPreview.debugOnVideoControllerDisposed?.call();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const _VideoPlayError();
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    if (controller.value.hasError) {
      return const _VideoPlayError();
    }

    final buffering = controller.value.isBuffering;
    return Center(
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio == 0
            ? 16 / 9
            : controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            VideoPlayer(controller),
            if (buffering)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            // Play/pause tap target leaves the scrub bar free (below).
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: 40,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (controller.value.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                },
                child: AnimatedOpacity(
                  opacity: controller.value.isPlaying ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: const Center(
                    child: Icon(
                      Icons.play_circle_fill,
                      size: 72,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ),
            VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              colors: const VideoProgressColors(
                playedColor: Colors.white,
                backgroundColor: Colors.white24,
                bufferedColor: Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
