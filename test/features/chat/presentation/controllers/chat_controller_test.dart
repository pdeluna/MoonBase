import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_local_data_source_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_outbox_local_data_source_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_outbox_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_feed.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_freshness.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/game_summary.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/play_chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/stream_messages.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/chat_controller.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _MockPlayChatGame extends Mock implements PlayChatGame {}

/// Text-only sends never touch media storage; fail loudly if they do.
class _UnusedMediaStorage implements MediaStorage {
  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw StateError('MediaStorage must not be touched in this test');

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw StateError('MediaStorage must not be touched in this test');

  @override
  Future<String> resolveUri(String key) =>
      throw StateError('MediaStorage must not be touched in this test');

  @override
  String? posterKeyFor(String videoKey) => null;
  @override
  Future<void> delete(String key) =>
      throw StateError('MediaStorage must not be touched in this test');
}

class _SilentStreamRepo implements ChatRepository {
  final controller = StreamController<ChatFeed>();

  @override
  Stream<ChatFeed> streamMessages(BaseId baseId) => controller.stream;

  @override
  Future<Either<Failure, List<Message>>> listMessages({
    required BaseId baseId,
    DateTime? before,
    int limit = 50,
  }) async =>
      const Right(<Message>[]);

  @override
  Future<Either<Failure, Message>> sendMessage({
    required BaseId baseId,
    required UserId userId,
    required String content,
    List<MediaRef> media = const [],
    MessageId? messageId,
    ChatGame? game,
    MessageId? replyToId,
    ChatLocation? location,
    List<String>? mentionUids,
  }) =>
      throw UnimplementedError();

  @override
  Future<Either<Failure, void>> editMessage({
    required BaseId baseId,
    required MessageId messageId,
    required String text,
  }) async =>
      const Right(null);

  @override
  Future<Either<Failure, void>> deleteMessage({
    required BaseId baseId,
    required MessageId messageId,
  }) async =>
      const Right(null);
}

ChatOutboxRepositoryImpl _memoryOutbox() =>
    ChatOutboxRepositoryImpl(local: InMemoryChatOutboxDataSource());

void main() {
  group('ChatController with in-memory repo', () {
    late InMemoryChatLocalDataSource ds;
    late ChatRepositoryImpl repo;
    late ChatController c;

    T expectData<T>(AsyncValue<T> av) => av.when(
          data: (v) => v,
          loading: () => fail('expected data, got loading'),
          error: (e, st) => fail('expected data, got error: $e'),
        );

    setUp(() {
      ds = InMemoryChatLocalDataSource();
      repo = ChatRepositoryImpl(local: ds);
      c = ChatController(
        SendMessage(
          repo,
          stagingStorage: _UnusedMediaStorage(),
          cloudStorage: _UnusedMediaStorage(),
        ),
        StreamMessages(repo),
        outbox: _memoryOutbox(),
      );
    });

    test('load empty then send updates via stream', () async {
      await c.load('b1');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final empty = expectData(c.state.feed);
      expect(empty.messages, isEmpty);
      expect(empty.freshness, ChatFreshness.live);

      await c.send('b1', 'u1', 'hello');
      // Windows clock ticks are coarser than 1ms; a tie sorts as insertion
      // order and this assertion wants newest first.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await c.send('b1', 'u2', 'world');

      // allow stream to deliver
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final feed = expectData(c.state.feed);
      // Controller keeps newest first so ListView(reverse: true) shows newest at bottom
      expect(feed.messages.map((m) => m.content).toList(), ['world', 'hello']);
      expect(feed.freshness, ChatFreshness.live);
    });
  });

  test('load stays loading until the stream emits', () async {
    final repo = _SilentStreamRepo();
    final c = ChatController(
      SendMessage(
        repo,
        stagingStorage: _UnusedMediaStorage(),
        cloudStorage: _UnusedMediaStorage(),
      ),
      StreamMessages(repo),
      outbox: _memoryOutbox(),
    );

    await c.load('b1');
    expect(c.state.feed.isLoading, isTrue);

    repo.controller.add(
      const ChatFeed(messages: [], freshness: ChatFreshness.cached),
    );
    await Future<void>.delayed(Duration.zero);

    final feed = c.state.feed.when(
      data: (v) => v,
      loading: () => fail('expected data, got loading'),
      error: (e, st) => fail('expected data, got error: $e'),
    );
    expect(feed.freshness, ChatFreshness.cached);

    await repo.controller.close();
    c.dispose();
  });

  group('playGame', () {
    late InMemoryChatLocalDataSource ds;
    late InMemoryChatOutboxDataSource outboxStore;
    late ChatRepositoryImpl repo;
    late _MockPlayChatGame mockPlay;
    late ChatController c;

    setUpAll(() {
      registerFallbackValue(const PlayChatGameParams(
        baseId: BaseId('fallback-base'),
        requestId: MessageId('fallback-msg'),
        request: CoinFlipRequest(),
        isOffline: false,
      ));
    });

    setUp(() {
      ds = InMemoryChatLocalDataSource();
      outboxStore = InMemoryChatOutboxDataSource();
      repo = ChatRepositoryImpl(local: ds);
      mockPlay = _MockPlayChatGame();
      c = ChatController(
        SendMessage(
          repo,
          stagingStorage: _UnusedMediaStorage(),
          cloudStorage: _UnusedMediaStorage(),
        ),
        StreamMessages(repo),
        outbox: ChatOutboxRepositoryImpl(local: outboxStore),
        playChatGame: () => mockPlay,
        now: () => DateTime.utc(2026, 6, 1, 12),
      );
    });

    tearDown(() => c.dispose());

    const requestId = MessageId('req-1');
    const request = CoinFlipRequest();

    test('online → GamePlayed with no localMessage; no pending/outbox/send',
        () async {
      when(() => mockPlay(any())).thenAnswer(
        (_) async => const Right(ServerGameRequested(requestId)),
      );

      final result = await c.playGame(
        baseId: 'b1',
        userId: 'u1',
        request: request,
        requestId: requestId,
        isOffline: false,
      );

      expect(result, isA<Right<Failure, GamePlayed>>());
      final played = (result as Right<Failure, GamePlayed>).value;
      expect(played.messageId, requestId);
      expect(played.localMessage, isNull);
      expect(c.state.pending, isEmpty);
      expect(outboxStore.rows, isEmpty);
      expect(await ds.listMessages(baseId: 'b1'), isEmpty);
    });

    test('offline → queues local game through outbox and SendMessage',
        () async {
      final localGame = CoinFlipGame(
        source: GameSource.local,
        face: CoinFace.heads,
        playedAt: DateTime.utc(2026, 6, 1, 12),
      );
      when(() => mockPlay(any())).thenAnswer(
        (_) async => Right(LocalGameRolled(localGame)),
      );

      final result = await c.playGame(
        baseId: 'b1',
        userId: 'u1',
        request: request,
        requestId: requestId,
        isOffline: true,
      );

      expect(result, isA<Right<Failure, GamePlayed>>());
      final played = (result as Right<Failure, GamePlayed>).value;
      expect(played.messageId, requestId);
      final local = played.localMessage!;
      expect(local.id, requestId);
      expect(local.game, localGame);
      expect(local.content, gameFallbackText(localGame));
      expect(local.syncStatus, SyncStatus.uploading);
      expect(c.state.pending.single.message.id, requestId);
      expect(outboxStore.rows.single.game, localGame);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final sent = await ds.listMessages(baseId: 'b1');
      expect(sent.single.game, localGame);
      expect(sent.single.id, requestId.value);
    });

    test('failure → Left; nothing pending or persisted', () async {
      when(() => mockPlay(any())).thenAnswer(
        (_) async => const Left(ValidationFailure('x')),
      );

      final result = await c.playGame(
        baseId: 'b1',
        userId: 'u1',
        request: request,
        requestId: requestId,
        isOffline: false,
      );

      expect(result, isA<Left<Failure, GamePlayed>>());
      expect(
        (result as Left<Failure, GamePlayed>).value.message,
        'x',
      );
      expect(c.state.pending, isEmpty);
      expect(outboxStore.rows, isEmpty);
    });

    test('not wired → Left(UnknownFailure)', () async {
      final unwired = ChatController(
        SendMessage(
          repo,
          stagingStorage: _UnusedMediaStorage(),
          cloudStorage: _UnusedMediaStorage(),
        ),
        StreamMessages(repo),
        outbox: ChatOutboxRepositoryImpl(local: outboxStore),
      );

      final result = await unwired.playGame(
        baseId: 'b1',
        userId: 'u1',
        request: request,
        requestId: requestId,
        isOffline: false,
      );

      expect(result, isA<Left<Failure, GamePlayed>>());
      expect(
        (result as Left<Failure, GamePlayed>).value,
        isA<UnknownFailure>(),
      );
      unwired.dispose();
    });

    test('requestId and isOffline are passed through to PlayChatGame',
        () async {
      when(() => mockPlay(any())).thenAnswer(
        (_) async => const Right(ServerGameRequested(requestId)),
      );

      await c.playGame(
        baseId: 'b1',
        userId: 'u1',
        request: request,
        requestId: requestId,
        isOffline: true,
      );

      final params = verify(() => mockPlay(captureAny())).captured.single
          as PlayChatGameParams;
      expect(params.requestId, requestId);
      expect(params.isOffline, isTrue);
      expect(params.baseId, const BaseId('b1'));
    });
  });
}
