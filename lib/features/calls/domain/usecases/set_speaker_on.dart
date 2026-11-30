import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

class SetSpeakerOnParams {
  const SetSpeakerOnParams({required this.on});

  final bool on;
}

/// Passes [SetSpeakerOnParams.on] through to the media session.
class SetSpeakerOn implements UseCase<Unit, SetSpeakerOnParams> {
  const SetSpeakerOn(this.media);

  final CallMediaSession media;

  @override
  Future<Either<Failure, Unit>> call(SetSpeakerOnParams params) =>
      guard(() async {
        await media.setSpeakerOn(params.on);
        return Unit.instance;
      });
}
