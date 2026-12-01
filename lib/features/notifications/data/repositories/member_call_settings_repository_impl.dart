import 'dart:async';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/member_call_settings_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/data/member_call_settings_fields.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/member_call_settings.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/member_call_settings_repository.dart';

final StreamTransformer<MemberCallSettings, MemberCallSettings>
    _mapSettingsErrors =
    StreamTransformer<MemberCallSettings, MemberCallSettings>.fromHandlers(
  handleError: (
    Object error,
    StackTrace stackTrace,
    EventSink<MemberCallSettings> sink,
  ) {
    sink.addError(mapException(error), stackTrace);
  },
);

/// Maps the settings doc and wraps the write in [guardVoid].
///
/// Stream errors become [Failure]s. The write is unbounded, same as other
/// settings writes: there is no write-sized timeout.
class MemberCallSettingsRepositoryImpl implements MemberCallSettingsRepository {
  MemberCallSettingsRepositoryImpl({required this.source});

  final MemberCallSettingsDataSource source;

  @override
  Stream<MemberCallSettings> watch({
    required BaseId baseId,
    required UserId userId,
  }) {
    return source
        .watch(baseId: baseId.value, uid: userId.value)
        .map(memberCallSettingsFromDoc)
        .transform(_mapSettingsErrors);
  }

  @override
  Future<Either<Failure, void>> setCallStartedMuted({
    required BaseId baseId,
    required UserId userId,
    required bool muted,
  }) {
    return guardVoid(
      () => source.set(
        baseId: baseId.value,
        uid: userId.value,
        data: memberCallSettingsFields(
          callStartedMuted: muted,
          updatedBy: userId.value,
        ),
      ),
    );
  }
}
