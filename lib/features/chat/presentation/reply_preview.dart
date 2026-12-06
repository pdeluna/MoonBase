import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

/// Body line for a reply quote looked up from the in-memory feed.
///
/// Missing original → "Original message was deleted". Otherwise the first
/// line of text, or "Photo" / "Video" / "Game" when there is no text.
String replyBodyPreview(Message? original) {
  if (original == null) return 'Original message was deleted';
  if (original.game != null) return 'Game';
  final text = original.content.trim();
  if (text.isNotEmpty) {
    return text.split('\n').first;
  }
  if (original.media.any((m) => m.type == MediaType.video)) return 'Video';
  if (original.media.isNotEmpty) return 'Photo';
  return 'Original message was deleted';
}
