import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/data/chat_mute_fields.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/chat_mute_remote_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/member_call_settings_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_mute_repository.dart';

final StreamTransformer<ChatMuteSettings, ChatMuteSettings> _mapMuteErrors =
    StreamTransformer<ChatMuteSettings, ChatMuteSettings>.fromHandlers(
  handleError: (
    Object error,
    StackTrace stackTrace,
    EventSink<ChatMuteSettings> sink,
  ) {
    sink.addError(mapException(error), stackTrace);
  },
);

/// Watches `memberSettings` for [chatMutedUntil]; writes go through the
/// `setChatMute` callable (server clock).
class ChatMuteRepositoryImpl implements ChatMuteRepository {
  ChatMuteRepositoryImpl({
    required this.source,
    required this.remote,
  });

  final MemberCallSettingsDataSource source;
  final ChatMuteRemoteDataSource remote;

  @override
  Stream<ChatMuteSettings> watch({
    required BaseId baseId,
    required UserId userId,
  }) {
    return source
        .watch(baseId: baseId.value, uid: userId.value)
        .map(chatMuteSettingsFromDoc)
        .transform(_mapMuteErrors);
  }

  @override
  Future<Either<Failure, void>> setMute({
    required BaseId baseId,
    required ChatMuteChoice choice,
  }) {
    return guardVoid(() async {
      try {
        await remote
            .setChatMute(
              baseId: baseId.value,
              choice: choice.wire,
            )
            .timeout(kGuardTimeout);
      } on FirebaseFunctionsException catch (error) {
        final Failure? mapped = _chatMuteFailure(error);
        if (mapped != null) throw mapped;
        rethrow;
      }
    });
  }
}

Failure? _chatMuteFailure(FirebaseFunctionsException error) {
  return switch (error.code) {
    'invalid-argument' => const ValidationFailure(
        "That mute option isn't available. Try again.",
      ),
    _ => null,
  };
}
