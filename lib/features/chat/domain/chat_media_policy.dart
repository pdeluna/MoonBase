import 'package:moonbase_skeleton/features/media/domain/entities/media_constraints.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

/// Media types supported by the current cloud-chat persistence contract.
///
/// Firebase Storage and Firestore persist JPEG images and a single MP4 video
/// per message. Keeping this policy in the domain layer gives the picker and
/// send use case one source of truth. Mixing photos with a video, or sending
/// more than one video, is rejected in [SendMessage] and in Firestore rules.
abstract final class ChatMediaPolicy {
  static const Set<MediaType> allowedTypes = <MediaType>{
    MediaType.image,
    MediaType.video,
  };

  /// Snack when staging swaps photo↔video exclusivity in the composer.
  static const videoAloneSnack = 'A video is sent on its own.';

  static bool allows(MediaType type) => allowedTypes.contains(type);
}

/// Outcome of applying photo↔video exclusivity when staging attachments.
class ChatMediaStageResult {
  const ChatMediaStageResult({
    required this.next,
    required this.dropped,
    required this.showAloneSnack,
  });

  final List<MediaRef> next;
  final List<MediaRef> dropped;
  final bool showAloneSnack;
}

/// One video alone, or up to [maxPhotos] photos — never mixed.
///
/// Staging a video replaces any staged photos (and any prior video). Staging
/// photos replaces a staged video. Used by the chat composer so the strip
/// cannot drift from [SendMessage] / Firestore rules.
ChatMediaStageResult stageExclusiveChatMedia({
  required List<MediaRef> current,
  required List<MediaRef> picked,
  int maxPhotos = MediaConstraints.maxMediaPerMessageDefault,
}) {
  if (picked.isEmpty) {
    return ChatMediaStageResult(
      next: List<MediaRef>.unmodifiable(current),
      dropped: const [],
      showAloneSnack: false,
    );
  }

  final incomingVideo = picked.where((m) => m.type == MediaType.video);
  final incomingImages = picked.where((m) => m.type == MediaType.image);
  final hadVideo = current.any((m) => m.type == MediaType.video);
  final hadImages = current.any((m) => m.type == MediaType.image);

  var showAloneSnack = false;
  final List<MediaRef> next;

  if (incomingVideo.isNotEmpty) {
    showAloneSnack = hadImages || hadVideo || incomingImages.isNotEmpty;
    next = [incomingVideo.first];
  } else {
    final List<MediaRef> photos;
    if (hadVideo) {
      showAloneSnack = true;
      photos = [...incomingImages];
    } else {
      photos = [...current, ...incomingImages];
    }
    next = photos.length > maxPhotos ? photos.sublist(0, maxPhotos) : photos;
  }

  final keptIds = next.map((m) => m.id).toSet();
  final dropped = [
    ...current.where((m) => !keptIds.contains(m.id)),
    ...picked.where((m) => !keptIds.contains(m.id)),
  ];

  return ChatMediaStageResult(
    next: List<MediaRef>.unmodifiable(next),
    dropped: dropped,
    showAloneSnack: showAloneSnack,
  );
}
