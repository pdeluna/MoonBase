import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';

/// Per-base chat mute. Only `setChatMute` writes `chatMutedUntil`.
abstract class ChatMuteRepository {
  Stream<ChatMuteSettings> watch({
    required BaseId baseId,
    required UserId userId,
  });

  Future<Either<Failure, void>> setMute({
    required BaseId baseId,
    required ChatMuteChoice choice,
  });
}
