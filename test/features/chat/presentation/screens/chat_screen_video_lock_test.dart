import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../calls/presentation/idle_call_overrides.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_outbox_local_data_source_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_outbox_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_feed.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_freshness.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/stream_messages.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/chat_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_screen_vm_provider.dart';
import 'package:moonbase_skeleton/features/chat/presentation/screens/chat_screen.dart';
import 'package:moonbase_skeleton/features/chat/presentation/viewmodels/chat_screen_vm.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_composer.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/reactions/data/datasources/reaction_data_source_impl.dart';
import 'package:moonbase_skeleton/features/reactions/data/repositories/reaction_repository_impl.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/providers/reaction_providers.dart';

class _IdleRepo implements ChatRepository {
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
  }) async =>
      throw StateError('send not used');

  @override
  Stream<ChatFeed> streamMessages(BaseId baseId) => Stream.value(
        const ChatFeed(messages: [], freshness: ChatFreshness.live),
      );

  @override
  Future<Either<Failure, List<Message>>> listMessages({
    required BaseId baseId,
    DateTime? before,
    int limit = 50,
  }) async =>
      const Right(<Message>[]);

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

class _UnusedMediaStorage implements MediaStorage {
  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw StateError('unused');

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw StateError('unused');

  @override
  Future<String> resolveUri(String key) => throw StateError('unused');

  @override
  String? posterKeyFor(String videoKey) => null;
  @override
  Future<void> delete(String key) => throw StateError('unused');
}

class _SeededController extends ChatController {
  _SeededController()
      : super(
          SendMessage(
            _IdleRepo(),
            stagingStorage: _UnusedMediaStorage(),
            cloudStorage: _UnusedMediaStorage(),
          ),
          StreamMessages(_IdleRepo()),
          outbox: ChatOutboxRepositoryImpl(
            local: InMemoryChatOutboxDataSource(),
          ),
        );

  void seedPending(List<PendingSend> pending) {
    state = ChatState(
      feed: const AsyncValue.data(
        ChatFeed(messages: [], freshness: ChatFreshness.live),
      ),
      pending: pending,
    );
  }
}

void main() {
  final base = Base(
    id: const BaseId('b1'),
    name: 'Base 1',
    ownerUserId: const UserId('u1'),
    createdAt: DateTime(2026),
  );
  const user = User(id: UserId('u1'), nickname: 'kiddo');

  Future<_SeededController> pumpScreen(WidgetTester tester) async {
    late _SeededController controller;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...idleCallProviderOverrides(),
          reactionRepositoryProvider.overrideWithValue(
            ReactionRepositoryImpl(source: InMemoryReactionDataSource()),
          ),
          chatScreenVmProvider.overrideWithValue(ChatScreenVM(
            selectedBase: base,
            currentUser: user,
            messages: const [],
            isLoading: false,
            error: null,
            canSendMessage: true,
          )),
          chatControllerProvider.overrideWith((ref) {
            controller = _SeededController();
            return controller;
          }),
          effectiveSelectedBaseProvider.overrideWith((ref) => null),
        ],
        child: const MaterialApp(home: ChatScreen()),
      ),
    );
    await tester.pump();
    return controller;
  }

  MessageComposer composer(WidgetTester tester) =>
      tester.widget<MessageComposer>(find.byType(MessageComposer));

  testWidgets(
      'pending video in this chat sets composer isSending (locks attach/send)',
      (tester) async {
    final controller = await pumpScreen(tester);
    controller.seedPending([
      PendingSend(
        message: Message(
          id: const MessageId('v1'),
          baseId: base.id,
          userId: user.id,
          content: '',
          createdAt: DateTime(2026),
          syncStatus: SyncStatus.uploading,
          media: const [
            MediaRef(
              id: MediaId('clip'),
              type: MediaType.video,
              storageKey: 'b1/clip.mp4',
            ),
          ],
        ),
      ),
    ]);
    await tester.pump();

    expect(composer(tester).isSending, isTrue);
  });

  testWidgets('pending photo in this chat leaves composer isSending false',
      (tester) async {
    final controller = await pumpScreen(tester);
    controller.seedPending([
      PendingSend(
        message: Message(
          id: const MessageId('p1'),
          baseId: base.id,
          userId: user.id,
          content: '',
          createdAt: DateTime(2026),
          syncStatus: SyncStatus.uploading,
          media: const [
            MediaRef(
              id: MediaId('pic'),
              type: MediaType.image,
              storageKey: 'b1/pic.jpg',
            ),
          ],
        ),
      ),
    ]);
    await tester.pump();

    expect(composer(tester).isSending, isFalse);
  });
}
