import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

class SwitchCamera implements UseCase<Unit, NoParams> {
  const SwitchCamera(this.media);

  final CallMediaSession media;

  @override
  Future<Either<Failure, Unit>> call(NoParams params) => guard(() async {
        await media.switchCamera();
        return Unit.instance;
      });
}
