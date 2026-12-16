import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_local_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_local_data_source_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/models/chat_message_batch.dart';
import 'package:moonbase_skeleton/features/chat/data/models/message_model.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_feed.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_freshness.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

class _StubBatchDs implements ChatLocalDataSource {
  _StubBatchDs(this._batches);

  final Stream<ChatMessageBatch> _batches;

  @override
  Stream<ChatMessageBatch> streamMessages(String baseId) => _batches;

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
  }) =>
      throw UnimplementedError();

  @override
  Future<void> editMessage({
    required String baseId,
    required String messageId,
    required String text,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteMessage({
    required String baseId,
    required String messageId,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<MessageModel>> listMessages({
    required String baseId,
    DateTime? before,
    int limit = 50,
  }) =>
      throw UnimplementedError();
}

void main() {
  group('ChatRepositoryImpl + InMemory DS', () {
    test('sendMessage then listMessages returns the message', () async {
      final ds = InMemoryChatLocalDataSource();
      final repo = ChatRepositoryImpl(local: ds);

      final sent = await repo.sendMessage(
          baseId: 'b1'.bid, userId: 'u1'.uid, content: 'hi');
      expect(sent, isA<Right<Failure, Message>>());
      final msg = (sent as Right<Failure, Message>).value;
      expect(msg.content, 'hi');

      final listed = await repo.listMessages(baseId: 'b1'.bid);
      final list = (listed as Right<Failure, List<Message>>).value;
      expect(list.length, 1);
      expect(list.single.id, msg.id);
    });

    test('sendMessage carries replyToId through to the entity', () async {
      final ds = InMemoryChatLocalDataSource();
      final repo = ChatRepositoryImpl(local: ds);

      final sent = await repo.sendMessage(
        baseId: 'b1'.bid,
        userId: 'u1'.uid,
        content: 're',
        replyToId: 'orig-9'.mid,
      );
      final msg = (sent as Right<Failure, Message>).value;
      expect(msg.replyToId, 'orig-9'.mid);
    });

    test('streamMessages emits on new messages', () async {
      final ds = InMemoryChatLocalDataSource();
      final repo = ChatRepositoryImpl(local: ds);

      final stream = repo.streamMessages('b1'.bid);
      final events = <ChatFeed>[];
      final sub = stream.listen(events.add);

      await repo.sendMessage(
          baseId: 'b1'.bid, userId: 'u1'.uid, content: 'one');
      await repo.sendMessage(
          baseId: 'b1'.bid, userId: 'u2'.uid, content: 'two');

      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(events.isNotEmpty, true);
      expect(
          events.last.messages.map((m) => m.content).toList(), ['one', 'two']);
      expect(events.last.freshness, ChatFreshness.live);
    });

    test('fromCache true maps to ChatFreshness.cached', () async {
      final batches = StreamController<ChatMessageBatch>();
      final repo = ChatRepositoryImpl(local: _StubBatchDs(batches.stream));
      final events = <ChatFeed>[];
      final sub = repo.streamMessages('b1'.bid).listen(events.add);

      batches.add(const ChatMessageBatch(messages: [], fromCache: true));
      await Future<void>.delayed(Duration.zero);
      expect(events.single.freshness, ChatFreshness.cached);

      batches.add(const ChatMessageBatch(messages: [], fromCache: false));
      await Future<void>.delayed(Duration.zero);
      expect(events.last.freshness, ChatFreshness.live);

      await sub.cancel();
      await batches.close();
    });

    test('sendMessage carries media through to the persisted entity', () async {
      final ds = InMemoryChatLocalDataSource();
      final repo = ChatRepositoryImpl(local: ds);

      final media = <MediaRef>[
        const MediaRef(
          id: MediaId('img_0'),
          type: MediaType.image,
          storageKey: 'b1/img_0.jpg',
          sizeBytes: 4096,
          mimeType: 'image/jpeg',
        ),
        const MediaRef(
          id: MediaId('vid_0'),
          type: MediaType.video,
          storageKey: 'b1/vid_0.mp4',
          duration: Duration(seconds: 8),
          sizeBytes: 2000000,
          mimeType: 'video/mp4',
        ),
      ];

      final sent = await repo.sendMessage(
        baseId: 'b1'.bid,
        userId: 'u1'.uid,
        content: 'look',
        media: media,
      );

      expect(sent, isA<Right<Failure, Message>>());
      final msg = (sent as Right<Failure, Message>).value;
      expect(msg.media.length, 2);
      expect(msg.media.first.type, MediaType.image);
      expect(msg.media.last.duration, const Duration(seconds: 8));

      final listed = await repo.listMessages(baseId: 'b1'.bid);
      final list = (listed as Right<Failure, List<Message>>).value;
      expect(list.single.media.length, 2);
      expect(list.single.media.map((m) => m.storageKey).toList(),
          ['b1/img_0.jpg', 'b1/vid_0.mp4']);
    });

    test('sendMessage honours a client-chosen messageId (outbox retry)',
        () async {
      final ds = InMemoryChatLocalDataSource();
      final repo = ChatRepositoryImpl(local: ds);

      final sent = await repo.sendMessage(
        baseId: 'b1'.bid,
        userId: 'u1'.uid,
        content: 'hi',
        messageId: 'client-uuid-1'.mid,
      );

      final msg = (sent as Right<Failure, Message>).value;
      expect(msg.id, 'client-uuid-1'.mid);
      final listed = await repo.listMessages(baseId: 'b1'.bid);
      final list = (listed as Right<Failure, List<Message>>).value;
      expect(list.single.id, 'client-uuid-1'.mid);
    });

    test('editMessage updates text via the local DS', () async {
      final ds = InMemoryChatLocalDataSource();
      final repo = ChatRepositoryImpl(local: ds);
      final sent = await repo.sendMessage(
        baseId: 'b1'.bid,
        userId: 'u1'.uid,
        content: 'hi',
      );
      final id = (sent as Right<Failure, Message>).value.id;

      final edited = await repo.editMessage(
        baseId: 'b1'.bid,
        messageId: id,
        text: 'hi edited',
      );
      expect(edited, isA<Right<Failure, void>>());

      final listed = await repo.listMessages(baseId: 'b1'.bid);
      final msg = (listed as Right<Failure, List<Message>>).value.single;
      expect(msg.content, 'hi edited');
      expect(msg.editedAt, isNotNull);
    });

    test('deleteMessage removes the doc via the local DS', () async {
      final ds = InMemoryChatLocalDataSource();
      final repo = ChatRepositoryImpl(local: ds);
      final sent = await repo.sendMessage(
        baseId: 'b1'.bid,
        userId: 'u1'.uid,
        content: 'bye',
      );
      final id = (sent as Right<Failure, Message>).value.id;

      final deleted = await repo.deleteMessage(
        baseId: 'b1'.bid,
        messageId: id,
      );
      expect(deleted, isA<Right<Failure, void>>());

      final listed = await repo.listMessages(baseId: 'b1'.bid);
      expect((listed as Right<Failure, List<Message>>).value, isEmpty);
    });
  });

  group('unacknowledged local writes (S1 B-c + edit)', () {
    MessageModel model(
      String id,
      String content, {
      DateTime? createdAt,
      DateTime? editedAt,
    }) =>
        MessageModel(
          id: id,
          baseId: 'b1',
          userId: 'u1',
          content: content,
          createdAt: createdAt ?? DateTime.utc(2026, 9, 27, 12),
          editedAt: editedAt,
        );

    test('pending create echo (createdAt null → unacknowledged) stays hidden',
        () async {
      final batches = StreamController<ChatMessageBatch>();
      final repo = ChatRepositoryImpl(local: _StubBatchDs(batches.stream));
      final events = <ChatFeed>[];
      final sub = repo.streamMessages('b1'.bid).listen(events.add);

      // Data source only tags create echoes (isPendingCreateEcho). Simulate
      // that contract: local-1 is unacknowledged; old is not.
      expect(
        isPendingCreateEcho(hasPendingWrites: true, createdAt: null),
        isTrue,
      );

      batches.add(ChatMessageBatch(
        messages: [model('old', 'earlier'), model('local-1', 'hello')],
        fromCache: true,
        unacknowledgedIds: const {'local-1'},
      ));
      await Future<void>.delayed(Duration.zero);

      expect(events.single.freshness, ChatFreshness.cached);
      expect(events.single.messages.map((m) => m.id.value), ['old']);
      expect(events.single.messages.single.content, 'earlier');

      await sub.cancel();
      await batches.close();
    });

    test(
        'pending edit (createdAt set, editedAt null) stays visible with new text',
        () async {
      final batches = StreamController<ChatMessageBatch>();
      final repo = ChatRepositoryImpl(local: _StubBatchDs(batches.stream));
      final events = <ChatFeed>[];
      final sub = repo.streamMessages('b1'.bid).listen(events.add);

      // Edit: hasPendingWrites but createdAt already resolved → not a create
      // echo, so unacknowledgedIds stays empty.
      expect(
        isPendingCreateEcho(
          hasPendingWrites: true,
          createdAt: Timestamp.fromDate(DateTime.utc(2026, 9, 27, 12)),
        ),
        isFalse,
      );

      final pendingEdit = MessageModel.fromFirestore('m-edit', 'b1', {
        'authorUid': 'u1',
        'text': 'new text',
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 9, 27, 12)),
        'editedAt': null,
        'schemaVersion': 1,
        'mediaPaths': <String>[],
      });
      expect(pendingEdit.editedAt, isNull);
      expect(pendingEdit.content, 'new text');

      batches.add(ChatMessageBatch(
        messages: [pendingEdit],
        fromCache: true,
        unacknowledgedIds: const {},
      ));
      await Future<void>.delayed(Duration.zero);

      expect(events.single.messages, hasLength(1));
      expect(events.single.messages.single.id.value, 'm-edit');
      expect(events.single.messages.single.content, 'new text');
      expect(events.single.messages.single.editedAt, isNull);

      await sub.cancel();
      await batches.close();
    });

    test('acknowledged message is visible', () async {
      final batches = StreamController<ChatMessageBatch>();
      final repo = ChatRepositoryImpl(local: _StubBatchDs(batches.stream));
      final events = <ChatFeed>[];
      final sub = repo.streamMessages('b1'.bid).listen(events.add);

      expect(
        isPendingCreateEcho(
          hasPendingWrites: false,
          createdAt: Timestamp.fromDate(DateTime.utc(2026, 9, 27, 12)),
        ),
        isFalse,
      );

      batches.add(ChatMessageBatch(
        messages: [
          model(
            'acked',
            'hello',
            editedAt: DateTime.utc(2026, 9, 28, 9),
          ),
        ],
        fromCache: false,
        unacknowledgedIds: const {},
      ));
      await Future<void>.delayed(Duration.zero);

      expect(events.single.messages.map((m) => m.id.value), ['acked']);
      expect(events.single.messages.single.content, 'hello');
      expect(
        events.single.messages.single.editedAt,
        DateTime.utc(2026, 9, 28, 9),
      );
      expect(events.single.freshness, ChatFreshness.live);

      await sub.cancel();
      await batches.close();
    });

    test('a send that never gets a server ack is NetworkTimeoutFailure', () {
      fakeAsync((async) {
        final repo = ChatRepositoryImpl(local: _HangingChatDs());
        late Either<Failure, Message> result;
        repo
            .sendMessage(baseId: 'b1'.bid, userId: 'u1'.uid, content: 'hi')
            .then((r) => result = r);

        async.elapse(kChatSendAckTimeout);
        async.flushMicrotasks();

        final failure = result.match((f) => f, (_) => fail('expected Left'));
        expect(failure, isA<NetworkTimeoutFailure>());
        expect(
          failure.message,
          'Chat send was not acknowledged by the server.',
        );
        expect(userMessage(failure), kNetworkTimeoutCopy);
        expect(userMessage(failure), isNot(contains('acknowledged')));
      });
    });

    test('editMessage that never completes is NetworkTimeoutFailure', () {
      fakeAsync((async) {
        final repo = ChatRepositoryImpl(local: _HangingChatDs());
        late Either<Failure, void> result;
        repo
            .editMessage(
              baseId: 'b1'.bid,
              messageId: 'm1'.mid,
              text: 'x',
            )
            .then((r) => result = r);

        async.elapse(kGuardTimeout);
        async.flushMicrotasks();

        expect(
          result.match((f) => f, (_) => null),
          isA<NetworkTimeoutFailure>(),
        );
      });
    });

    test('deleteMessage that never completes is NetworkTimeoutFailure', () {
      fakeAsync((async) {
        final repo = ChatRepositoryImpl(local: _HangingChatDs());
        late Either<Failure, void> result;
        repo
            .deleteMessage(baseId: 'b1'.bid, messageId: 'm1'.mid)
            .then((r) => result = r);

        async.elapse(kGuardTimeout);
        async.flushMicrotasks();

        expect(
          result.match((f) => f, (_) => null),
          isA<NetworkTimeoutFailure>(),
        );
      });
    });
  });
}

class _HangingChatDs implements ChatLocalDataSource {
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
  }) =>
      Completer<MessageModel>().future;

  @override
  Future<void> editMessage({
    required String baseId,
    required String messageId,
    required String text,
  }) =>
      Completer<void>().future;

  @override
  Future<void> deleteMessage({
    required String baseId,
    required String messageId,
  }) =>
      Completer<void>().future;

  @override
  Stream<ChatMessageBatch> streamMessages(String baseId) =>
      const Stream.empty();

  @override
  Future<List<MessageModel>> listMessages({
    required String baseId,
    DateTime? before,
    int limit = 50,
  }) =>
      Completer<List<MessageModel>>().future;
}
