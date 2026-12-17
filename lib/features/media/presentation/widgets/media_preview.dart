import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';

/// Scale above this locks paging so a sideways drag pans the photo.
const double _kZoomLocksPaging = 1.01;

/// Full-screen viewer for one photo or video, or a swipeable set.
///
/// [gallery] is the swipe set. A single item, or a set that does not
/// contain [media], stays one page. Images pinch-zoom. While zoomed in,
/// sideways drags pan the photo and do not change the page. Videos show
/// a play button and do not autoplay; leaving the page pauses them.
/// Save copies the current page into the device gallery.
///
/// The current page and its neighbours have their URIs resolved before
/// the swipe. Scheme-agnostic: [MediaStorage.resolveUri], then file or
/// cached-network image, or `VideoPlayerController.file` / `networkUrl`.
///
/// Network images use [CachedNetworkImage] with [cacheKey] =
/// [MediaRef.storageKey], never the tokenized download URL. Resolve
/// failures fall to a broken-image icon. Video resolve/init failures show
/// "Couldn't play this video." with a close control.
class MediaPreview extends ConsumerStatefulWidget {
  const MediaPreview({
    super.key,
    required this.media,
    this.gallery = const [],
  });

  final MediaRef media;

  /// Photos and videos to swipe, in display order. Empty opens [media] alone.
  final List<MediaRef> gallery;

  /// Test hook: fired when a video [VideoPlayerController] is disposed.
  @visibleForTesting
  static VoidCallback? debugOnVideoControllerDisposed;

  /// Pushes this preview as a fullscreen modal route.
  static Future<void> open(
    BuildContext context,
    MediaRef media, {
    List<MediaRef> gallery = const [],
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MediaPreview(media: media, gallery: gallery),
      ),
    );
  }

  @override
  ConsumerState<MediaPreview> createState() => _MediaPreviewState();
}

List<MediaRef> _previewPages(List<MediaRef> gallery, MediaRef media) {
  if (gallery.length < 2) return [media];
  final index = gallery.indexWhere((item) => item.id == media.id);
  if (index < 0) return [media];
  return gallery;
}

int _previewStart(List<MediaRef> pages, MediaRef media) {
  final index = pages.indexWhere((item) => item.id == media.id);
  return index < 0 ? 0 : index;
}

class _MediaPreviewState extends ConsumerState<MediaPreview> {
  late final List<MediaRef> _pages;
  late int _index;
  PageController? _pageController;
  final Map<String, Future<String>> _uris = {};
  var _zoomed = false;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _pages = _previewPages(widget.gallery, widget.media);
    _index = _previewStart(_pages, widget.media);
    if (_pages.length > 1) {
      _pageController = PageController(initialPage: _index)
        ..addListener(_onPageTick);
    }
  }

  void _onPageTick() {
    final controller = _pageController;
    if (controller == null || !controller.hasClients || !mounted) return;
    final page = controller.page;
    if (page == null) return;
    final next = page.round().clamp(0, _pages.length - 1);
    if (next == _index) return;
    setState(() => _index = next);
  }

  void _setZoomed(bool zoomed) {
    if (!mounted || zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
  }

  Future<void> _saveCurrent() async {
    if (_saving || _index >= _pages.length) return;
    setState(() => _saving = true);
    final result =
        await ref.read(saveMediaToGalleryProvider).call(_pages[_index]);
    if (!mounted) return;
    setState(() => _saving = false);
    final message = result.fold((failure) => failure.message, (_) => 'Saved');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _prefetch(MediaStorage storage) {
    final from = _index - 1 < 0 ? 0 : _index - 1;
    final to = _index + 1 >= _pages.length ? _pages.length - 1 : _index + 1;
    for (var i = from; i <= to; i++) {
      final key = _pages[i].storageKey;
      _uris.putIfAbsent(key, () => storage.resolveUri(key));
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(mediaStorageProvider);
    _prefetch(storage);
    final page = _pages[_index];
    final body = _pages.length == 1
        ? _ResolvedPage(
            media: page,
            uri: _uris[page.storageKey]!,
            active: true,
            onZoomed: _setZoomed,
          )
        : PageView.builder(
            controller: _pageController,
            physics: _zoomed
                ? const NeverScrollableScrollPhysics()
                : const PageScrollPhysics(),
            itemCount: _pages.length,
            itemBuilder: (context, i) {
              final item = _pages[i];
              return _ResolvedPage(
                key: ValueKey(item.id.value),
                media: item,
                uri: _uris[item.storageKey]!,
                active: i == _index,
                onZoomed: i == _index ? _setZoomed : _ignoreZoom,
              );
            },
          );

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            key: const Key('save-media'),
            tooltip: 'Save',
            onPressed: _saving ? null : () => unawaited(_saveCurrent()),
            icon: const Icon(Icons.save_alt),
          ),
        ],
      ),
      body: body,
    );
  }
}

void _ignoreZoom(bool _) {}

class _ResolvedPage extends StatelessWidget {
  const _ResolvedPage({
    super.key,
    required this.media,
    required this.uri,
    required this.active,
    required this.onZoomed,
  });

  final MediaRef media;
  final Future<String> uri;
  final bool active;
  final ValueChanged<bool> onZoomed;

  @override
  Widget build(BuildContext context) {
    final isVideo = media.type == MediaType.video;
    return FutureBuilder<String>(
      future: uri,
      builder: (context, snap) {
        if (snap.hasError ||
            (snap.connectionState == ConnectionState.done &&
                snap.data == null)) {
          return isVideo
              ? const _VideoPlayError()
              : const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white,
                    size: 48,
                  ),
                );
        }
        if (snap.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }
        final resolved = snap.data!;
        switch (media.type) {
          case MediaType.image:
            return _ImagePreview(
              uri: resolved,
              cacheKey: media.storageKey,
              onZoomed: onZoomed,
            );
          case MediaType.video:
            return _VideoPreview(uri: resolved, active: active);
        }
      },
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

class _ImagePreview extends StatefulWidget {
  const _ImagePreview({
    required this.uri,
    required this.cacheKey,
    required this.onZoomed,
  });

  final String uri;
  final String cacheKey;
  final ValueChanged<bool> onZoomed;

  @override
  State<_ImagePreview> createState() => _ImagePreviewState();
}

class _ImagePreviewState extends State<_ImagePreview> {
  final TransformationController _transform = TransformationController();
  var _zoomed = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
  }

  void _onTransform() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > _kZoomLocksPaging;
    if (zoomed == _zoomed) return;
    _zoomed = zoomed;
    widget.onZoomed(zoomed);
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransform);
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      transformationController: _transform,
      minScale: 1,
      maxScale: 5,
      panEnabled: _zoomed,
      boundaryMargin: const EdgeInsets.all(120),
      child: Center(child: _image()),
    );
  }

  Widget _image() {
    final parsed = Uri.tryParse(widget.uri);
    final scheme = parsed?.scheme ?? '';
    if (scheme == 'http' || scheme == 'https') {
      return CachedNetworkImage(
        imageUrl: widget.uri,
        cacheKey: widget.cacheKey,
        fit: BoxFit.contain,
        placeholder: (_, __) => const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
        errorWidget: (_, __, ___) => const Icon(
          Icons.broken_image_outlined,
          color: Colors.white,
          size: 48,
        ),
      );
    }

    final path =
        scheme == 'file' ? Uri.parse(widget.uri).toFilePath() : widget.uri;
    return Image(
      image: FileImage(File(path)),
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(
        Icons.broken_image_outlined,
        color: Colors.white,
        size: 48,
      ),
    );
  }
}

class _VideoPreview extends StatefulWidget {
  const _VideoPreview({required this.uri, required this.active});

  final String uri;
  final bool active;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  VideoPlayerController? _controller;
  var _failed = false;
  var _starting = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _initController();
  }

  @override
  void didUpdateWidget(_VideoPreview old) {
    super.didUpdateWidget(old);
    if (!widget.active) {
      _controller?.pause();
      return;
    }
    if (_controller == null && !_failed && !_starting) _initController();
  }

  Future<void> _initController() async {
    _starting = true;
    VideoPlayerController? controller;
    try {
      final parsed = Uri.tryParse(widget.uri);
      final scheme = parsed?.scheme ?? '';
      controller = (scheme == 'http' || scheme == 'https')
          ? VideoPlayerController.networkUrl(Uri.parse(widget.uri))
          : VideoPlayerController.file(
              File(
                scheme == 'file'
                    ? Uri.parse(widget.uri).toFilePath()
                    : widget.uri,
              ),
            );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() => _controller = controller);
      if (!widget.active) controller.pause();
    } catch (_) {
      await controller?.dispose();
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      _starting = false;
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
