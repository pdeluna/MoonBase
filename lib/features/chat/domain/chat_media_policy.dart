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

  static bool allows(MediaType type) => allowedTypes.contains(type);
}
