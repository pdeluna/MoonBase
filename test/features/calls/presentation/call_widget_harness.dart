import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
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
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';

void registerCallWidgetFallbacks() {
  registerFallbackValue(
    JoinCallParams(scope: CallScope.base(const BaseId('fallback'))),
  );
  registerFallbackValue(const NoParams());
  registerFallbackValue(const SetMutedParams(muted: false));
  registerFallbackValue(const SetSpeakerOnParams(on: false));
  registerFallbackValue(const SetCameraEnabledParams(enabled: false));
}

class HarnessJoinCall extends Mock implements JoinCall {}

class HarnessLeaveCall extends Mock implements LeaveCall {}

class HarnessSetMuted extends Mock implements SetMuted {}

class HarnessSetSpeakerOn extends Mock implements SetSpeakerOn {}

class _FeedStream extends Stream<LiveCallFeed> {
  _FeedStream(this.seed, this.events);

  final LiveCallFeed? seed;
  final Stream<LiveCallFeed> events;

  @override
  StreamSubscription<LiveCallFeed> listen(
    void Function(LiveCallFeed event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final sub = events.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
    final seed = this.seed;
    if (seed != null) onData?.call(seed);
    return sub;
  }
}

class HarnessCallRepository implements CallRepository {
  final _events = StreamController<LiveCallFeed>.broadcast(sync: true);
  LiveCallFeed? seed;

  void add(LiveCallFeed feed) => _events.add(feed);

  Future<void> close() => _events.close();

  @override
  Stream<LiveCallFeed> watchLiveCall(CallScope scope) =>
      _FeedStream(seed, _events.stream);

  @override
  Future<Either<Failure, CallTicket>> joinCall(
    CallScope scope, {
    CallId? callId,
  }) {
    throw StateError('join goes through JoinCall');
  }
}

class HarnessCallMedia implements CallMediaSession {
  @override
  CallSessionSnapshot current =
      const CallSessionSnapshot(state: CallSessionState.idle);
  @override
  List<CallParticipant> currentParticipants = const [];
  final snapshotEvents =
      StreamController<CallSessionSnapshot>.broadcast(sync: true);
  final participantEvents =
      StreamController<List<CallParticipant>>.broadcast(sync: true);

  void emit(
    CallSessionSnapshot snapshot, {
    List<CallParticipant>? participants,
  }) {
    current = snapshot;
    if (participants != null) {
      currentParticipants = List<CallParticipant>.unmodifiable(participants);
    }
    snapshotEvents.add(snapshot);
  }

  @override
  Stream<CallSessionSnapshot> get snapshots => snapshotEvents.stream;

  @override
  Stream<List<CallParticipant>> get participants => participantEvents.stream;

  @override
  Future<void> connect(CallTicket ticket) async {}

  @override
  Future<void> leave() async {}

  @override
  Future<void> setMicEnabled(bool enabled) async {}

  @override
  Future<void> setSpeakerOn(bool on) async {}

  final cameraCalls = <bool>[];
  var switchCalls = 0;
  Object? cameraError;

  /// When set, [setCameraEnabled] waits on this before completing.
  Completer<void>? cameraHold;

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    final hold = cameraHold;
    if (hold != null) await hold.future;
    final error = cameraError;
    if (error != null) throw error;
    cameraCalls.add(enabled);
  }

  @override
  Future<void> switchCamera() async {
    switchCalls += 1;
  }

  Future<void> close() async {
    await snapshotEvents.close();
    await participantEvents.close();
  }
}

MemberPresentation _defaultPresent(String userId) {
  return MemberPresentation(
    nickname: 'Member $userId',
    nameColor: const Color(0xFF1565C0),
  );
}

/// One real [CallController] over fake join/leave/media, for widget tests.
class CallWidgetHarness {
  CallWidgetHarness({this.baseId = 'base-1'});

  final String baseId;
  final HarnessCallRepository repo = HarnessCallRepository();
  final HarnessCallMedia media = HarnessCallMedia();
  final HarnessJoinCall join = HarnessJoinCall();
  final HarnessLeaveCall leave = HarnessLeaveCall();
  final HarnessSetMuted mute = HarnessSetMuted();
  final HarnessSetSpeakerOn speaker = HarnessSetSpeakerOn();
  MemberPresentation Function(String userId) present = _defaultPresent;
  CallController? controller;

  CallScope get scope => CallScope.base(BaseId(baseId));

  void start() {
    controller = CallController(
      scope: scope,
      watchLiveCall: WatchLiveCall(repo),
      joinCall: join,
      leaveCall: leave,
      setMuted: mute,
      setSpeakerOn: speaker,
      setCameraEnabled: SetCameraEnabled(media),
      switchCamera: SwitchCamera(media),
      media: media,
    );
  }

  List<Override> get overrides => [
        callControllerProvider.overrideWith((ref, scope) => controller!),
        memberPresentationProvider.overrideWith((ref, id) => present(id)),
      ];

  Future<void> close() async {
    final current = controller;
    // Riverpod disposes this same instance when the test tree unmounts.
    // StateNotifier.dispose asserts mounted, so a second call throws.
    if (current != null && current.mounted) current.dispose();
    await repo.close();
    await media.close();
  }
}
