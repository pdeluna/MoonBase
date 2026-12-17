import 'dart:async';
import 'dart:math';
import 'package:moonbase_skeleton/features/chat/data/models/chat_message_batch.dart';
import 'package:moonbase_skeleton/features/chat/data/models/message_model.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_local_data_source.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';

/// DEV-ONLY in-memory messages; resets on hot restart.
class InMemoryChatLocalDataSource implements ChatLocalDataSource {
  final Map<String, List<MessageModel>> _byBase =
      {}; // baseId -> messages (newest last)
  final Map<String, StreamController<ChatMessageBatch>> _controllers = {};

  String _genId() {
    final r = Random();
    return 'm_${DateTime.now().microsecondsSinceEpoch}_${r.nextInt(1 << 32)}';
  }

  StreamController<ChatMessageBatch> _ctrl(String baseId) {
    return _controllers.putIfAbsent(
      baseId,
      () => StreamController<ChatMessageBatch>.broadcast(onListen: () {
        // seed with current list
        _controllers[baseId]!.add(_batchFor(baseId));
      }),
    );
  }

  ChatMessageBatch _batchFor(String baseId) => ChatMessageBatch(
        messages: List<MessageModel>.unmodifiable(
          _byBase[baseId] ?? const <MessageModel>[],
        ),
        fromCache: false,
      );

  void _emit(String baseId) {
    final c = _controllers[baseId];
    if (c != null && !c.isClosed) c.add(_batchFor(baseId));
  }

  @override
  Stream<ChatMessageBatch> streamMessages(String baseId) =>
      _ctrl(baseId).stream;

  @override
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
  }) async {
    final msg = MessageModel(
      id: messageId ?? _genId(),
      baseId: baseId,
      userId: userId,
      content: content,
      createdAt: DateTime.now(),
      media: List<MediaRef>.unmodifiable(media),
      game: game,
      replyToId: game == null ? replyToId : null,
      location: location,
      mentionUids: mentionUids,
    );
    final list = _byBase.putIfAbsent(baseId, () => <MessageModel>[]);
    list.add(msg);
    // ensure newest last
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _emit(baseId);
    return msg;
  }

  @override
  Future<void> editMessage({
    required String baseId,
    required String messageId,
    required String text,
  }) async {
    final list = _byBase[baseId];
    if (list == null) return;
    final i = list.indexWhere((m) => m.id == messageId);
    if (i < 0) return;
    final prev = list[i];
    list[i] = MessageModel(
      id: prev.id,
      baseId: prev.baseId,
      userId: prev.userId,
      content: text,
      createdAt: prev.createdAt,
      media: prev.media,
      syncStatus: prev.syncStatus,
      game: prev.game,
      replyToId: prev.replyToId,
      editedAt: DateTime.now().toUtc(),
    );
    _emit(baseId);
  }

  @override
  Future<void> deleteMessage({
    required String baseId,
    required String messageId,
  }) async {
    final list = _byBase[baseId];
    if (list == null) return;
    list.removeWhere((m) => m.id == messageId);
    _emit(baseId);
  }

  @override
  Future<List<MessageModel>> listMessages({
    required String baseId,
    DateTime? before,
    int limit = 50,
  }) async {
    final list = List<MessageModel>.from(_byBase[baseId] ?? const []);
    // older-than pagination (newest last internally)
    final filtered = before == null
        ? list
        : list.where((m) => m.createdAt.isBefore(before)).toList();
    // return last N (oldest to newest)
    final start = filtered.length > limit ? filtered.length - limit : 0;
    return filtered.sublist(start);
  }
}
