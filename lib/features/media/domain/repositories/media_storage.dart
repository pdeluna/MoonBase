import 'dart:async';
import 'dart:developer' as developer;

/// Whether a media send is compressing or uploading.
enum MediaUploadPhase { preparing, uploading }

/// One progress snapshot for a media send. [fraction] is 0 to 1.
class MediaUploadProgress {
  const MediaUploadProgress({
    required this.fraction,
    required this.phase,
    required this.canCancel,
  });

  /// 0 to 1. Whole-percent labels use floor, so 100% means finished.
  final double fraction;

  final MediaUploadPhase phase;

  /// False after [MediaUploadControl.cancel] or
  /// [MediaUploadControl.markCreateStarted].
  final bool canCancel;

  @override
  bool operator ==(Object other) =>
      other is MediaUploadProgress &&
      other.fraction == fraction &&
      other.phase == phase &&
      other.canCancel == canCancel;

  @override
  int get hashCode => Object.hash(fraction, phase, canCancel);
}

/// Progress out and cancel in for one [MediaStorage] put or one send.
///
/// Lives on the media port so Firebase and compressor types stay in data.
/// A child control ([parent] + [mapFraction]) remaps one put onto a send.
class MediaUploadControl {
  MediaUploadControl({
    this.onProgress,
    MediaUploadControl? parent,
    double Function(double fraction)? mapFraction,
    bool reportProgress = true,
  })  : _parent = parent,
        _mapFraction = mapFraction,
        _reportProgress = reportProgress;

  /// Called when the whole percentage, the phase, or [canCancel] changes.
  final void Function(MediaUploadProgress progress)? onProgress;

  final MediaUploadControl? _parent;
  final double Function(double fraction)? _mapFraction;
  final bool _reportProgress;

  bool _cancelled = false;
  bool _createStarted = false;
  double _lastFraction = 0;
  int? _lastPercent;
  MediaUploadPhase? _lastPhase;
  Future<void> Function()? _stop;

  /// True after [cancel]. A child reads the parent.
  bool get isCancelled => _parent?.isCancelled ?? _cancelled;

  /// False after [cancel] or [markCreateStarted]. A child reads the parent.
  bool get canCancel =>
      _parent?.canCancel ?? (!_cancelled && !_createStarted);

  /// Reports [fraction] in 0..1 for [phase]. Never goes backwards on the
  /// root control. Emits only when the floored percent or [phase] changes.
  /// A control built with `reportProgress: false` ignores reports and still
  /// passes cancel and stop to [parent].
  void report(double fraction, MediaUploadPhase phase) {
    if (!_reportProgress) return;
    if (_parent != null) {
      final mapped = _mapFraction?.call(fraction) ?? fraction;
      _parent.report(mapped, phase);
      return;
    }
    final clamped = fraction.clamp(0.0, 1.0).toDouble();
    if (clamped < _lastFraction) return;
    _lastFraction = clamped;
    final percent = (clamped * 100).floor();
    if (_lastPercent == percent && _lastPhase == phase) return;
    _lastPercent = percent;
    _lastPhase = phase;
    _emit();
  }

  /// Marks the send cancelled and stops the running step.
  void cancel() {
    if (_parent != null) {
      _parent.cancel();
      return;
    }
    if (_cancelled || _createStarted) return;
    _cancelled = true;
    _emit();
    unawaited(stopRunningStep());
  }

  /// Stops the running compress or upload without marking a user cancel.
  ///
  /// A stop that throws is logged, not rethrown. No-op when nothing is
  /// attached.
  Future<void> stopRunningStep() async {
    if (_parent != null) {
      await _parent.stopRunningStep();
      return;
    }
    final stop = _stop;
    if (stop == null) return;
    try {
      await stop();
    } catch (e, st) {
      developer.log(
        'MediaUploadControl: stop failed — $e',
        name: 'media',
        stackTrace: st,
      );
    }
  }

  /// Hides cancel. Further [cancel] calls do nothing.
  void markCreateStarted() {
    if (_parent != null) {
      _parent.markCreateStarted();
      return;
    }
    if (_createStarted) return;
    _createStarted = true;
    _emit();
  }

  /// Registers the running step's stop. If already cancelled, runs it at once.
  void attachStop(Future<void> Function() stop) {
    if (_parent != null) {
      _parent.attachStop(stop);
      return;
    }
    _stop = stop;
    if (_cancelled) unawaited(stopRunningStep());
  }

  /// Drops the running step's stop. Call when the step ends.
  void clearStop() {
    if (_parent != null) {
      _parent.clearStop();
      return;
    }
    _stop = null;
  }

  void _emit() {
    onProgress?.call(
      MediaUploadProgress(
        fraction: _lastFraction,
        phase: _lastPhase ?? MediaUploadPhase.uploading,
        canCancel: canCancel,
      ),
    );
  }
}

/// Persists and resolves opaque media blobs.
///
/// `MediaStorage` is the **only** abstraction in the codebase that knows the
/// difference between a file on disk and a remote object. Domain code receives
/// `MediaRef`; widgets receive `MediaRef` and ask `MediaStorage.resolveUri` to
/// turn the opaque [MediaRef.storageKey] into a URI Flutter can render
/// (`file://...` or `https://...`).
///
/// Phase 3 implementation: `LocalFileMediaStorage` (writes under the app
/// documents directory). Phase 4: `CloudMediaStorage` (signed URLs over HTTP).
/// Swapping is a one-line override in `main.dart`; no other call site changes.
///
/// See `docs/PHASE3_DOD_ACTION_LIST.md` §0.3.3.
abstract class MediaStorage {
  /// Persist [bytes] under [key]. Implementations may choose whether [key] is
  /// authoritative (caller-supplied) or whether the impl rewrites it; the
  /// returned String is always the canonical key the caller should store.
  ///
  /// [key] is expected to be base-scoped and content-addressable, e.g.
  /// `<baseId>/<uuid>.<ext>`. Callers must never pass an absolute path.
  ///
  /// [control] is optional. Null keeps a silent put. When set, the
  /// implementation reports upload progress on it.
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  });

  /// Persist a file already on disk under [key] without loading it into
  /// Dart heap. Used for video upload (transcode → Storage `putFile`).
  ///
  /// [filePath] is an absolute filesystem path. The returned String is the
  /// canonical key (cloud path for Firebase).
  ///
  /// [control] is optional. Null keeps a silent put. When set, the
  /// implementation reports prepare and upload progress on it.
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  });

  /// Turn a previously-stored [key] into a URI a Flutter widget can render.
  /// Local impl returns `file://...`; cloud impl returns `https://...`.
  Future<String> resolveUri(String key);

  /// Storage key of the poster image for a video stored at [videoKey],
  /// or null when this storage has no posters.
  String? posterKeyFor(String videoKey);

  /// Best-effort delete; no-op if the underlying object is already gone.
  Future<void> delete(String key);
}
