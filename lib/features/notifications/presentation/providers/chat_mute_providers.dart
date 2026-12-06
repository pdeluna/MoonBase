import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_mute_repository.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';

final chatMuteRepositoryProvider = Provider<ChatMuteRepository>((ref) {
  throw UnimplementedError('Provide ChatMuteRepository in main.dart');
});

/// The signed-in user's chat mute for [baseId].
///
/// No signed-in user yields [ChatMuteSettings.none] and does not open a
/// listener. A missing doc from the repository also means not muted.
final chatMuteSettingsProvider =
    StreamProvider.family<ChatMuteSettings, BaseId>((ref, baseId) {
  final UserId? userId = ref.watch(signedInUserIdProvider).asData?.value;
  if (userId == null) {
    return Stream<ChatMuteSettings>.value(ChatMuteSettings.none);
  }
  return ref.watch(chatMuteRepositoryProvider).watch(
        baseId: baseId,
        userId: userId,
      );
});
