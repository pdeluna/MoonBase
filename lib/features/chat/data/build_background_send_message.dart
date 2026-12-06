import 'package:moonbase_skeleton/features/chat/data/datasources/chat_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/platform/unused_media_storage.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';

/// Wires [SendMessage] without Riverpod for FLN / iOS quick-reply isolates.
SendMessage buildBackgroundSendMessage() {
  const UnusedMediaStorage unused = UnusedMediaStorage();
  return SendMessage(
    ChatRepositoryImpl(local: ChatFirestoreDataSource()),
    stagingStorage: unused,
    cloudStorage: unused,
  );
}
