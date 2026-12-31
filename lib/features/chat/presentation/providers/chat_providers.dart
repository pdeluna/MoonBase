import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_game_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_outbox.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/delete_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/edit_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/play_chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/stream_messages.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/list_messages.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';

/// Override at app root with a concrete repo.
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  throw UnimplementedError('Provide ChatRepository in app wiring');
});

/// Device-local pending-send outbox. Override at app root with
/// `ChatOutboxRepositoryImpl(local: ChatOutboxSharedPrefsDataSource(prefs))`.
final chatOutboxProvider = Provider<ChatOutbox>((ref) {
  throw UnimplementedError('Provide ChatOutbox in app wiring');
});

/// Online chat games. Override at app root with
/// `ChatGameRepositoryImpl(remote: ChatGameFunctionsDataSource())`.
final chatGameRepositoryProvider = Provider<ChatGameRepository>((ref) {
  throw UnimplementedError('Provide ChatGameRepository in app wiring');
});

final playChatGameUseCaseProvider =
    Provider((ref) => PlayChatGame(ref.read(chatGameRepositoryProvider)));

/// `SendMessage` orchestrates upload-then-create (Week 5 task 3 pass 2), so
/// it takes the staging storage (where the picker persisted bytes) and the
/// cloud storage (compress + upload) alongside the chat repo.
final sendMessageUseCaseProvider = Provider((ref) => SendMessage(
      ref.read(chatRepositoryProvider),
      stagingStorage: ref.read(mediaStorageProvider),
      cloudStorage: ref.read(cloudMediaStorageProvider),
    ));
final streamMessagesUseCaseProvider =
    Provider((ref) => StreamMessages(ref.read(chatRepositoryProvider)));
final listMessagesUseCaseProvider =
    Provider((ref) => ListMessages(ref.read(chatRepositoryProvider)));
final editMessageUseCaseProvider =
    Provider((ref) => EditMessage(ref.read(chatRepositoryProvider)));
final deleteMessageUseCaseProvider =
    Provider((ref) => DeleteMessage(ref.read(chatRepositoryProvider)));

/// In-memory upload progress keyed by message id. Not persisted.
class UploadProgressNotifier
    extends StateNotifier<Map<String, MediaUploadProgress>> {
  UploadProgressNotifier() : super(const {});

  /// Writes [progress] for [id].
  void set(String id, MediaUploadProgress progress) {
    state = {...state, id: progress};
  }

  /// Drops the entry for [id] when present.
  void clear(String id) {
    if (!state.containsKey(id)) return;
    final next = Map<String, MediaUploadProgress>.from(state)..remove(id);
    state = next;
  }
}

/// In-memory upload progress keyed by message id. Not on chat state.
final uploadProgressProvider = StateNotifierProvider<UploadProgressNotifier,
    Map<String, MediaUploadProgress>>(
  (ref) => UploadProgressNotifier(),
);
