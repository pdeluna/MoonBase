import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_repository.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/join_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/leave_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_camera_enabled.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_muted.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_speaker_on.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/switch_camera.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/watch_live_call.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/call_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/video/call_video_views.dart';

/// Override at app root with a concrete repo.
final callRepositoryProvider = Provider<CallRepository>((ref) {
  throw UnimplementedError('Provide CallRepository in app wiring');
});

/// Override at app root with a concrete media session. One session is shared
/// across scopes; [callControllerProvider] is per scope.
final callMediaSessionProvider = Provider<CallMediaSession>((ref) {
  throw UnimplementedError('Provide CallMediaSession in app wiring');
});

final watchLiveCallUseCaseProvider =
    Provider((ref) => WatchLiveCall(ref.read(callRepositoryProvider)));

final joinCallUseCaseProvider = Provider(
  (ref) => JoinCall(
    ref.read(callRepositoryProvider),
    ref.read(callMediaSessionProvider),
  ),
);

final leaveCallUseCaseProvider =
    Provider((ref) => LeaveCall(ref.read(callMediaSessionProvider)));

final setMutedUseCaseProvider =
    Provider((ref) => SetMuted(ref.read(callMediaSessionProvider)));

final setSpeakerOnUseCaseProvider =
    Provider((ref) => SetSpeakerOn(ref.read(callMediaSessionProvider)));

final setCameraEnabledUseCaseProvider =
    Provider((ref) => SetCameraEnabled(ref.read(callMediaSessionProvider)));

final switchCameraUseCaseProvider =
    Provider((ref) => SwitchCamera(ref.read(callMediaSessionProvider)));

/// Live video for call tiles. Placeholder by default (tests, no call);
/// main.dart overrides it with the LiveKit implementation.
final callVideoViewsProvider =
    Provider<CallVideoViews>((ref) => const PlaceholderCallVideoViews());

/// Plain family, not `autoDispose`. A recreated controller does not own the
/// running call until the feed delivers its id, and it would reset the mute
/// and speaker toggles while the real mic may be off.
final callControllerProvider =
    StateNotifierProvider.family<CallController, CallState, CallScope>(
  (ref, scope) => CallController(
    scope: scope,
    watchLiveCall: ref.read(watchLiveCallUseCaseProvider),
    joinCall: ref.read(joinCallUseCaseProvider),
    leaveCall: ref.read(leaveCallUseCaseProvider),
    setMuted: ref.read(setMutedUseCaseProvider),
    setSpeakerOn: ref.read(setSpeakerOnUseCaseProvider),
    setCameraEnabled: ref.read(setCameraEnabledUseCaseProvider),
    switchCamera: ref.read(switchCameraUseCaseProvider),
    media: ref.read(callMediaSessionProvider),
  ),
);
