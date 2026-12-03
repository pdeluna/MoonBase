import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_elapsed.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/call_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/locked_call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:moonbase_skeleton/features/calls/presentation/video/call_video_views.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/ring_sheet.dart';

/// The open call for one base.
///
/// Back pops this route and leaves the call running. Only Leave hangs up.
/// Failures are shown by the chat screen, which stays mounted under the
/// route, so this screen does not listen to [CallState.lastFailure].
///
/// The route is pushed before the callable returns. "Connecting…" covers
/// both [CallState.isJoining] and [CallSessionState.connecting]. The route
/// pops when [CallState.isJoining] is false and the session is idle: a
/// join that never started, a failed join, a leave, or a remote end. An
/// open ring sheet is popped with it. A join that does start sets
/// [CallState.isJoining] before the push.
///
/// While a locked-call claim is held, Back asks for unlock instead of
/// leaving, Ring is hidden, and a finish for this base ends the claim
/// instead of popping.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key, required this.baseId});

  final String baseId;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  var _popScheduled = false;

  /// False until this screen has been active for the current claim (or for
  /// an unlocked call). Stops a locked handoff from ending the claim when
  /// leave makes the session idle before join sets [CallState.isJoining].
  var _sawActiveSession = false;
  String? _trackedClaimCallId;

  CallScope get _scope => CallScope.base(BaseId(widget.baseId));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(callControllerProvider(_scope));
    final LockedCall? claim = ref.watch(lockedCallModeProvider);
    if (claim?.callId != _trackedClaimCallId) {
      _trackedClaimCallId = claim?.callId;
      // A new claim (handoff) starts fresh. Clearing the claim after
      // endLockedCall must not reopen the unlocked pop path.
      if (claim != null) {
        _sawActiveSession = false;
        _popScheduled = false;
      }
    }
    final bool activeForClaim = state.isJoining ||
        (claim != null &&
            state.callId?.value == claim.callId &&
            state.session != CallSessionState.idle) ||
        (claim == null && state.session != CallSessionState.idle);
    if (activeForClaim) _sawActiveSession = true;
    ref.listen<CallState>(callControllerProvider(_scope), (_, next) {
      _popIfFinished(next);
    });
    _popIfFinished(state);

    final showToggles = state.session == CallSessionState.connected ||
        state.session == CallSessionState.reconnecting;
    final bool canPopNavigator = Navigator.of(context).canPop();
    return PopScope(
      canPop: claim == null && canPopNavigator,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        _onBack(claim);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Call'),
          // Locked accept uses go(), so the stack is empty and implyLeading
          // would hide Back. Always show it and route through [_onBack].
          leading: BackButton(onPressed: () => _onBack(claim)),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: DefaultTextStyle.merge(
                style: Theme.of(context).textTheme.titleMedium,
                child: state.connectedSince != null
                    ? Row(
                        children: [
                          Text(_status(state)),
                          const Text(' · '),
                          CallElapsedText(since: state.connectedSince!),
                        ],
                      )
                    : Text(_status(state)),
              ),
            ),
            Expanded(
              // Wrap (not GridView): every tile stays in the tree so finders
              // and TalkBack see off-screen participants. Same 1/2-column
              // layout and 3/4 aspect as a 2-column grid.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final count = state.participants.length;
                  final crossAxisCount = count <= 1 ? 1 : 2;
                  const padding = 8.0;
                  const spacing = 8.0;
                  final usableWidth = constraints.maxWidth -
                      padding * 2 -
                      spacing * (crossAxisCount - 1);
                  final tileWidth = usableWidth / crossAxisCount;
                  final tileHeight = tileWidth / (3 / 4);
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(padding),
                    child: Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: [
                        for (final participant in state.participants)
                          SizedBox(
                            width: tileWidth,
                            height: tileHeight,
                            child: _ParticipantTile(
                              key: ValueKey(participant.userId.value),
                              participant: participant,
                              scope: _scope,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (showToggles) ...[
              SwitchListTile(
                title: const Text('Mute'),
                value: state.isMuted,
                onChanged: (_) {
                  unawaited(
                    ref
                        .read(callControllerProvider(_scope).notifier)
                        .toggleMute(),
                  );
                },
              ),
              SwitchListTile(
                title: const Text('Speaker'),
                value: state.isSpeakerOn,
                onChanged: (_) {
                  unawaited(
                    ref
                        .read(callControllerProvider(_scope).notifier)
                        .toggleSpeaker(),
                  );
                },
              ),
              SwitchListTile(
                key: const Key('call-camera'),
                title: const Text('Camera'),
                value: state.isCameraOn,
                onChanged: state.isCameraChanging
                    ? null
                    : (_) {
                        unawaited(
                          ref
                              .read(callControllerProvider(_scope).notifier)
                              .toggleCamera(),
                        );
                      },
              ),
              if (claim == null && state.callId != null)
                ListTile(
                  key: const Key('call-ring'),
                  title: const Text('Ring'),
                  onTap: () {
                    final callId = state.callId;
                    if (callId == null) return;
                    unawaited(
                      RingSheet.show(
                        context,
                        RingScope(
                          baseId: BaseId(widget.baseId),
                          callId: callId,
                        ),
                      ),
                    );
                  },
                ),
            ],
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: TextButton(
                onPressed: () {
                  unawaited(
                    ref.read(callControllerProvider(_scope).notifier).leave(),
                  );
                },
                child: const Text('Leave'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onBack(LockedCall? claim) {
    if (claim != null) {
      unawaited(ref.read(ringPresenterProvider).requestDismissKeyguard());
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    context.go('/home');
  }

  void _popIfFinished(CallState state) {
    if (_popScheduled) return;
    if (state.isJoining || state.session != CallSessionState.idle) return;
    final LockedCall? claim = ref.read(lockedCallModeProvider);
    // A locked handoff can idle before join. Wait until this claim has been
    // active. Unlocked finishes still pop on the first idle.
    if (claim != null && !_sawActiveSession) return;
    _popScheduled = true;
    if (claim != null) {
      if (claim.baseId == widget.baseId) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final presenter = ref.read(ringPresenterProvider);
          await presenter.endLockedCall();
          if (!mounted) return;
          // Converge the projection before leaving, so the redirect allows /home.
          ref.read(lockedCallModeProvider.notifier).state =
              await presenter.readLockedCall();
          if (!mounted) return;
          context.go('/home');
        });
      }
      return;
    }
    // Back uses the navigator. Pop the same way, after this frame, so a
    // failure that lands during build does not pop mid-build. Pop back to
    // this route first so an open ring sheet goes with the call screen.
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (route != null) {
        navigator.popUntil((candidate) => candidate == route);
      }
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        context.go('/home');
      }
    });
  }
}

String _status(CallState state) {
  if (state.isJoining) return 'Connecting…';
  switch (state.session) {
    case CallSessionState.connecting:
    case CallSessionState.idle:
    case CallSessionState.ended:
      return 'Connecting…';
    case CallSessionState.connected:
      return 'Connected';
    case CallSessionState.reconnecting:
      return 'Reconnecting…';
  }
}

class _ParticipantTile extends ConsumerWidget {
  const _ParticipantTile({
    super.key,
    required this.participant,
    required this.scope,
  });

  final CallParticipant participant;
  final CallScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presentation = ref.watch(
      memberPresentationProvider(participant.userId.value),
    );
    final name = _participantName(presentation.nickname, participant);
    final colors = Theme.of(context).colorScheme;
    final avatar = _Avatar(
      name: name,
      background: colors.surfaceContainerHighest,
      nameColor: presentation.nameColor,
    );
    final video = participant.isCameraOn
        ? ref.watch(callVideoViewsProvider).participantVideo(
              participant.userId,
              source: CallVideoSource.camera,
              isLocal: participant.isLocal,
              placeholder: avatar,
            )
        : avatar;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: participant.isSpeaking
            ? Border.all(color: colors.primary, width: 3)
            : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            video,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ColoredBox(
                color: colors.scrim.withValues(alpha: 0.45),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(color: presentation.nameColor),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (participant.isLocal) const Text('(you)'),
                      if (participant.isMuted)
                        const Icon(Icons.mic_off, semanticLabel: 'Muted'),
                      if (participant.isSpeaking)
                        const Icon(
                          Icons.graphic_eq,
                          semanticLabel: 'Speaking',
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (participant.isLocal && participant.isCameraOn)
              Positioned(
                top: 4,
                right: 4,
                child: IconButton.filledTonal(
                  icon: const Icon(Icons.cameraswitch),
                  tooltip: 'Flip camera',
                  onPressed: () {
                    unawaited(
                      ref
                          .read(callControllerProvider(scope).notifier)
                          .switchCamera(),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.name,
    required this.background,
    required this.nameColor,
  });

  final String name;
  final Color background;
  final Color nameColor;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return ColoredBox(
      color: background,
      child: Center(
        child: CircleAvatar(
          radius: 32,
          backgroundColor: nameColor,
          child: Text(initial),
        ),
      ),
    );
  }
}

/// [CallParticipant.displayName] is the server's read of the nickname.
/// An empty one uses the profile nickname. Colour always comes from
/// `memberPresentationProvider`.
String _participantName(String nickname, CallParticipant participant) {
  if (participant.displayName.isNotEmpty) return participant.displayName;
  return nickname;
}
