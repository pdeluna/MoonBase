import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/member_call_settings.dart';

/// Per-member call alerts for one base.
///
/// The signed-in user reads and writes only their own doc. A missing doc
/// means alerts are on.
abstract class MemberCallSettingsRepository {
  Stream<MemberCallSettings> watch({
    required BaseId baseId,
    required UserId userId,
  });

  Future<Either<Failure, void>> setCallStartedMuted({
    required BaseId baseId,
    required UserId userId,
    required bool muted,
  });
}
