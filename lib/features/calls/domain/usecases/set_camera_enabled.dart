import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

class SetCameraEnabledParams {
  const SetCameraEnabledParams({required this.enabled});

  final bool enabled;
}

class SetCameraEnabled implements UseCase<Unit, SetCameraEnabledParams> {
  const SetCameraEnabled(this.media);

  final CallMediaSession media;

  @override
  Future<Either<Failure, Unit>> call(SetCameraEnabledParams params) =>
      guard(() async {
        await media.setCameraEnabled(params.enabled);
        return Unit.instance;
      });
}
