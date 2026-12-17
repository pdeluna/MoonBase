import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

/// Photos and videos from the chat screen, oldest first.
///
/// [messages] is newest first, which is how the chat screen holds them.
/// Pending messages are skipped. Attachments stay in their message order.
/// Equal timestamps keep the relative order of that newest-first list,
/// reversed, so they match the message stream.
List<MediaRef> chatGallery(List<Message> messages) {
  final rows = <({int index, DateTime at, List<MediaRef> media})>[];
  for (var i = 0; i < messages.length; i++) {
    final message = messages[i];
    if (message.isPending) continue;
    final media = <MediaRef>[
      for (final item in message.media)
        if (item.type == MediaType.image || item.type == MediaType.video) item,
    ];
    if (media.isEmpty) continue;
    rows.add((index: i, at: message.createdAt, media: media));
  }
  rows.sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    if (byTime != 0) return byTime;
    return b.index.compareTo(a.index);
  });
  return [for (final row in rows) ...row.media];
}
