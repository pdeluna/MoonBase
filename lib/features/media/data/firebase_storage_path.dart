import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

/// Sole constructor for Firebase Storage object paths used by MoonBase media.
///
/// Shape: `bases/{baseId}/media/{uuid}.jpg` (images) or
/// `bases/{baseId}/media/{uuid}.mp4` (videos).
///
/// Matches [`storage.rules`](../../../../storage.rules) path
/// `bases/{baseId}/media/{fileName}` and Firestore `mediaPaths` validation.
/// The leaf extension is the type signal everywhere (`.jpg` → image,
/// `.mp4` → video). Picker stays format-open for images — diverse picks
/// normalize to JPEG before upload. Videos are transcoded to H.264/AAC MP4.
///
/// Poster siblings (`{uuid}.poster.jpg`) are **not** message media paths —
/// derive them with [posterPathFor]; never put them in Firestore
/// `mediaPaths`. [cloudStoragePathFromKey] / [isFirebaseStoragePathForBase]
/// reject them. [cloudPathForResolve] accepts them for download URLs only.
///
/// Everything that reads, writes, or deletes cloud media must call this —
/// do not hand-build path strings elsewhere.
String storagePathFor({
  required BaseId baseId,
  required String uuid,
  MediaType type = MediaType.image,
}) {
  final ext = type == MediaType.video ? 'mp4' : 'jpg';
  return 'bases/${baseId.value}/media/$uuid.$ext';
}

/// Derived poster JPEG path for a cloud video object (not stored in Firestore).
///
/// `bases/{b}/media/{uuid}.mp4` → `bases/{b}/media/{uuid}.poster.jpg`.
/// Throws [ValidationFailure] unless [videoCloudPath] is a valid this-shape
/// `.mp4` media path.
String posterPathFor(String videoCloudPath) {
  final segments = videoCloudPath.split('/');
  if (segments.length != 4 ||
      segments[0] != 'bases' ||
      segments[2] != 'media') {
    throw const ValidationFailure('Invalid video storage path for poster.');
  }
  final baseId = BaseId(segments[1]);
  if (!isFirebaseStoragePathForBase(videoCloudPath, baseId) ||
      !videoCloudPath.endsWith('.mp4')) {
    throw const ValidationFailure('Poster requires a cloud .mp4 media path.');
  }
  final uuid = mediaUuidFromStoragePath(videoCloudPath);
  if (uuid == null) {
    throw const ValidationFailure('Invalid video storage path for poster.');
  }
  return 'bases/${baseId.value}/media/$uuid.poster.jpg';
}

/// UUID hex groups (same shape as Firestore media-path leaf).
final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// UUID-shaped `.jpg` or `.mp4` leaf matching Firestore media-path rules.
final _uuidMediaLeaf = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\.(jpg|mp4)$',
);

/// UUID-shaped `.poster.jpg` leaf (Storage only — never a Firestore mediaPath).
final _uuidPosterLeaf = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\.poster\.jpg$',
);

/// Local picker key: `<baseId>/<uuid>.<ext>` (exactly two path segments).
///
/// Rejects nested paths, `.thumb.jpg` poster siblings, empty segments, and
/// non-UUID leaves — those must fail loudly rather than mint a bad cloud path.
final _localMediaKey = RegExp(
  r'^([^/]+)/([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})\.[A-Za-z0-9]+$',
);

/// Extensions treated as video when rewriting a local key to a cloud path.
const _localVideoExts = {'mp4', 'mov', 'm4v', 'webm'};

/// True when [path] matches a locked Storage object path for [baseId]
/// (`bases/{baseId}/media/{uuid}.jpg` or `.mp4`).
bool isFirebaseStoragePathForBase(String path, BaseId baseId) {
  final prefix = 'bases/${baseId.value}/media/';
  if (!path.startsWith(prefix)) return false;
  final leaf = path.substring(prefix.length);
  return _uuidMediaLeaf.hasMatch(leaf);
}

/// Parses `{uuid}` from a path produced by [storagePathFor].
///
/// Returns null if the leaf is not a UUID-shaped `.jpg` or `.mp4`.
String? mediaUuidFromStoragePath(String path) {
  final segments = path.split('/');
  if (segments.length != 4) return null;
  if (segments[0] != 'bases' || segments[2] != 'media') return null;
  final leaf = segments[3];
  if (!_uuidMediaLeaf.hasMatch(leaf)) return null;
  return leaf.substring(0, leaf.length - 4); // strip .jpg / .mp4
}

/// [MediaType] implied by a cloud path leaf (`.mp4` → video, `.jpg` → image).
///
/// Poster siblings (`.poster.jpg`) are not message media — returns null.
MediaType? mediaTypeFromStoragePath(String path) {
  if (path.endsWith('.poster.jpg')) return null;
  if (path.endsWith('.mp4')) return MediaType.video;
  if (path.endsWith('.jpg')) return MediaType.image;
  return null;
}

/// True when [path] is a derived poster object for [baseId].
bool isPosterStoragePathForBase(String path, BaseId baseId) {
  final prefix = 'bases/${baseId.value}/media/';
  if (!path.startsWith(prefix)) return false;
  final leaf = path.substring(prefix.length);
  return _uuidPosterLeaf.hasMatch(leaf);
}

/// Maps a storage key to a cloud path for [MediaStorage.resolveUri] only.
///
/// Accepts the same inputs as [cloudStoragePathFromKey], plus canonical
/// `{uuid}.poster.jpg` poster paths. Message writers must still use
/// [cloudStoragePathFromKey] (which rejects posters).
String cloudPathForResolve(String key) {
  if (key.isEmpty || key.startsWith('/') || key.contains('..')) {
    throw const ValidationFailure('Invalid media storage key.');
  }
  final segments = key.split('/');
  if (segments.length == 4 &&
      segments[0] == 'bases' &&
      segments[2] == 'media') {
    final baseId = BaseId(segments[1]);
    if (isFirebaseStoragePathForBase(key, baseId) ||
        isPosterStoragePathForBase(key, baseId)) {
      return key;
    }
    throw const ValidationFailure('Invalid cloud media storage path.');
  }
  return cloudStoragePathFromKey(key);
}

/// Maps a [MediaStorage] key to the locked cloud object path.
///
/// Accepted inputs:
/// - Local picker key: `<baseId>/<uuid>.<ext>` (image exts → `.jpg` cloud;
///   video exts → `.mp4` cloud)
/// - Already-canonical cloud path: `bases/<baseId>/media/<uuid>.jpg|.mp4`
///
/// On any other shape (empty, `..`, absolute, nested, poster `.thumb.jpg`,
/// non-UUID leaf, wrong segment count): throws [ValidationFailure] — never
/// invents a path the Firestore regex would reject.
String cloudStoragePathFromKey(String key) {
  if (key.isEmpty || key.startsWith('/') || key.contains('..')) {
    throw const ValidationFailure('Invalid media storage key.');
  }

  final segments = key.split('/');
  if (segments.length == 4 &&
      segments[0] == 'bases' &&
      segments[2] == 'media') {
    final baseId = BaseId(segments[1]);
    if (!isFirebaseStoragePathForBase(key, baseId)) {
      throw const ValidationFailure('Invalid cloud media storage path.');
    }
    return key;
  }

  final match = _localMediaKey.firstMatch(key);
  if (match == null) {
    throw const ValidationFailure(
      'Invalid media storage key; expected "<baseId>/<uuid>.<ext>".',
    );
  }
  final baseId = match.group(1)!;
  final uuid = match.group(2)!;
  if (baseId.isEmpty || !_uuid.hasMatch(uuid)) {
    throw const ValidationFailure('Invalid media storage key.');
  }
  final ext = key.substring(key.lastIndexOf('.') + 1).toLowerCase();
  final type =
      _localVideoExts.contains(ext) ? MediaType.video : MediaType.image;
  return storagePathFor(baseId: BaseId(baseId), uuid: uuid, type: type);
}
