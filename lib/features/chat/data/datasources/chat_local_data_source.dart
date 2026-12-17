import 'package:moonbase_skeleton/features/chat/data/models/chat_message_batch.dart';
import 'package:moonbase_skeleton/features/chat/data/models/message_model.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';

abstract class ChatLocalDataSource {
  /// [messageId] is the optional client-chosen doc id (outbox retry); when
  /// null the implementation generates one.
  ///
  /// [replyToId] is the optional id of the message being replied to. Must
  /// not be set together with [game].
  Future<MessageModel> sendMessage({
    required String baseId,
    required String userId,
    required String content,
    List<MediaRef> media = const [],
    String? messageId,
    ChatGame? game,
    String? replyToId,
    ChatLocation? location,
    List<String> mentionUids = const [],
  });

  /// Author edit: updates `text` and sets `editedAt` to a server timestamp.
  Future<void> editMessage({
    required String baseId,
    required String messageId,
    required String text,
  });

  /// Deletes the message document. Storage media is left in place.
  Future<void> deleteMessage({
    required String baseId,
    required String messageId,
  });

  Stream<ChatMessageBatch> streamMessages(String baseId);

  Future<List<MessageModel>> listMessages({
    required String baseId,
    DateTime? before,
    int limit = 50,
  });
}
