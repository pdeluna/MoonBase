import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

/// Leaves the media session. The repository is not involved.
class LeaveCall implements UseCase<Unit, NoParams> {
  const LeaveCall(this.media);

  final CallMediaSession media;

  @override
  Future<Either<Failure, Unit>> call(NoParams params) => guard(() async {
        await media.leave();
        return Unit.instance;
      });
}
