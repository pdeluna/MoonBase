import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

class SetMutedParams {
  const SetMutedParams({required this.muted});

  /// True turns the microphone off.
  final bool muted;
}

/// Sets the microphone from a muted flag. `muted: true` calls
/// `setMicEnabled(false)`.
class SetMuted implements UseCase<Unit, SetMutedParams> {
  const SetMuted(this.media);

  final CallMediaSession media;

  @override
  Future<Either<Failure, Unit>> call(SetMutedParams params) => guard(() async {
        await media.setMicEnabled(!params.muted);
        return Unit.instance;
      });
}
