import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:moonbase_skeleton/features/calls/presentation/call_stage.dart';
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

  /// Preferred stage participant. Kept across camera-off so they return
  /// when the camera comes back; ignored in the voice layout.
  UserId? _selectedStage;

  /// Grid vs stage view. Ignored in the voice layout; resets on dispose.
  var _gridView = false;

  /// Stage-view chrome (status, strip, name chip, controls). Resets when
  /// switching views or when the screen is disposed.
  var _overlaysVisible = true;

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
    final layout = resolveCallStage(state.participants, _selectedStage);
    final bool videoLayout = layout.staged != null;
    final bool showGrid = videoLayout && _gridView;
    final bool stageFullscreen = videoLayout && !showGrid;
    final bool canPopNavigator = Navigator.of(context).canPop();

    final scaffold = Scaffold(
      extendBodyBehindAppBar: stageFullscreen,
      appBar: AppBar(
        title: const Text('Call'),
        backgroundColor: stageFullscreen ? Colors.transparent : null,
        elevation: stageFullscreen ? 0 : null,
        scrolledUnderElevation: stageFullscreen ? 0 : null,
        forceMaterialTransparency: stageFullscreen,
        foregroundColor: stageFullscreen ? Colors.white : null,
        // Locked accept uses go(), so the stack is empty and implyLeading
        // would hide Back. Always show it and route through [_onBack].
        leading: BackButton(onPressed: () => _onBack(claim)),
        actions: [
          if (videoLayout)
            IconButton(
              key: const Key('call-view-toggle'),
              icon: Icon(
                showGrid ? Icons.view_agenda : Icons.grid_view,
              ),
              tooltip: showGrid ? 'Stage view' : 'Grid view',
              onPressed: () {
                setState(() {
                  _gridView = !_gridView;
                  _overlaysVisible = true;
                });
              },
            ),
        ],
      ),
      body: stageFullscreen
          ? _FullscreenStage(
              layout: layout,
              scope: _scope,
              state: state,
              claim: claim,
              baseId: widget.baseId,
              showToggles: showToggles,
              overlaysVisible: _overlaysVisible,
              onToggleOverlays: () {
                setState(() => _overlaysVisible = !_overlaysVisible);
              },
              onSelectStrip: _selectStage,
            )
          : Column(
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
                  child: videoLayout
                      ? _GridBody(
                          layout: layout,
                          scope: _scope,
                          onSelect: _selectAndStage,
                        )
                      : _VoiceGrid(
                          participants: state.participants,
                          scope: _scope,
                        ),
                ),
                _ControlBar(
                  scope: _scope,
                  state: state,
                  claim: claim,
                  baseId: widget.baseId,
                  showToggles: showToggles,
                ),
              ],
            ),
    );

    return PopScope(
      canPop: claim == null && canPopNavigator,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        _onBack(claim);
      },
      child: stageFullscreen
          ? AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: scaffold,
            )
          : scaffold,
    );
  }

  void _selectStage(UserId userId) {
    setState(() => _selectedStage = userId);
  }

  void _selectAndStage(UserId userId) {
    setState(() {
      _selectedStage = userId;
      _gridView = false;
      _overlaysVisible = true;
    });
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

const _overlayFade = Duration(milliseconds: 200);
const _overlayScrim = Color(0x8C000000); // black ~55%

/// FaceTime-style stage: edge-to-edge video with floating chrome.
class _FullscreenStage extends StatelessWidget {
  const _FullscreenStage({
    required this.layout,
    required this.scope,
    required this.state,
    required this.claim,
    required this.baseId,
    required this.showToggles,
    required this.overlaysVisible,
    required this.onToggleOverlays,
    required this.onSelectStrip,
  });

  final CallStageLayout layout;
  final CallScope scope;
  final CallState state;
  final LockedCall? claim;
  final String baseId;
  final bool showToggles;
  final bool overlaysVisible;
  final VoidCallback onToggleOverlays;
  final ValueChanged<UserId> onSelectStrip;

  @override
  Widget build(BuildContext context) {
    final staged = layout.staged!;
    final stripHasItems =
        layout.stripVideo.isNotEmpty || layout.audioOnly.isNotEmpty;
    const statusStyle = TextStyle(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w500,
      shadows: [
        Shadow(blurRadius: 6, color: Color(0x99000000)),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggleOverlays,
            child: _StageFill(
              key: ValueKey('stage-${staged.userId.value}'),
              participant: staged,
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: !overlaysVisible,
            child: AnimatedOpacity(
              opacity: overlaysVisible ? 1 : 0,
              duration: _overlayFade,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_overlayScrim, Color(0x00000000)],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    // Sit below the transparent app bar.
                    padding: const EdgeInsets.only(top: kToolbarHeight),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: DefaultTextStyle.merge(
                            style: statusStyle,
                            child: state.connectedSince != null
                                ? Row(
                                    children: [
                                      Text(_status(state)),
                                      const Text(' · '),
                                      CallElapsedText(
                                        since: state.connectedSince!,
                                      ),
                                    ],
                                  )
                                : Text(_status(state)),
                          ),
                        ),
                        if (stripHasItems)
                          _ParticipantStrip(
                            video: layout.stripVideo,
                            audioOnly: layout.audioOnly,
                            scope: scope,
                            onSelectVideo: onSelectStrip,
                            floating: true,
                          ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: !overlaysVisible,
            child: AnimatedOpacity(
              opacity: overlaysVisible ? 1 : 0,
              duration: _overlayFade,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), _overlayScrim],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: _StageNameChip(
                          key: const Key('stage-name-chip'),
                          participant: staged,
                        ),
                      ),
                      _ControlBar(
                        scope: scope,
                        state: state,
                        claim: claim,
                        baseId: baseId,
                        showToggles: showToggles,
                        overVideo: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Edge-to-edge stage video: cover fit, no padding, corners, or border.
class _StageFill extends ConsumerWidget {
  const _StageFill({
    super.key,
    required this.participant,
  });

  final CallParticipant participant;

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
    if (!participant.isCameraOn) return avatar;
    return ref.watch(callVideoViewsProvider).participantVideo(
          participant.userId,
          source: CallVideoSource.camera,
          isLocal: participant.isLocal,
          placeholder: avatar,
          fit: CallVideoFit.cover,
        );
  }
}

class _StageNameChip extends ConsumerWidget {
  const _StageNameChip({
    super.key,
    required this.participant,
  });

  final CallParticipant participant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presentation = ref.watch(
      memberPresentationProvider(participant.userId.value),
    );
    final name = _participantName(presentation.nickname, participant);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                name,
                style: const TextStyle(color: Colors.white),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            if (participant.isLocal) ...[
              const SizedBox(width: 4),
              const Text('(you)', style: TextStyle(color: Colors.white70)),
            ],
            if (participant.isMuted) ...[
              const SizedBox(width: 6),
              const Icon(Icons.mic_off, size: 16, color: Colors.white, semanticLabel: 'Muted'),
            ],
            if (participant.isSpeaking) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.graphic_eq,
                size: 16,
                color: Colors.white,
                semanticLabel: 'Speaking',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Today's tile grid for voice (no cameras on).
class _VoiceGrid extends StatelessWidget {
  const _VoiceGrid({
    required this.participants,
    required this.scope,
  });

  final List<CallParticipant> participants;
  final CallScope scope;

  @override
  Widget build(BuildContext context) {
    // Wrap (not GridView): every tile stays in the tree so finders
    // and TalkBack see off-screen participants. Same 1/2-column
    // layout and 3/4 aspect as a 2-column grid.
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = participants.length;
        final crossAxisCount = count <= 1 ? 1 : 2;
        const padding = 8.0;
        const spacing = 8.0;
        final usableWidth =
            constraints.maxWidth - padding * 2 - spacing * (crossAxisCount - 1);
        final tileWidth = usableWidth / crossAxisCount;
        final tileHeight = tileWidth / (3 / 4);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(padding),
          child: Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final participant in participants)
                SizedBox(
                  width: tileWidth,
                  height: tileHeight,
                  child: _ParticipantTile(
                    key: ValueKey(participant.userId.value),
                    participant: participant,
                    scope: scope,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _GridBody extends StatelessWidget {
  const _GridBody({
    required this.layout,
    required this.scope,
    required this.onSelect,
  });

  final CallStageLayout layout;
  final CallScope scope;
  final ValueChanged<UserId> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (layout.audioOnly.isNotEmpty)
          _AudioOnlyRow(participants: layout.audioOnly),
        Expanded(
          child: _VideoFillGrid(
            participants: layout.video,
            scope: scope,
            onSelect: onSelect,
          ),
        ),
      ],
    );
  }
}

class _ParticipantStrip extends StatelessWidget {
  const _ParticipantStrip({
    required this.video,
    required this.audioOnly,
    required this.scope,
    required this.onSelectVideo,
    this.floating = false,
  });

  final List<CallParticipant> video;
  final List<CallParticipant> audioOnly;
  final CallScope scope;
  final ValueChanged<UserId> onSelectVideo;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    Widget videoTile(CallParticipant participant) {
      final tile = SizedBox(
        width: 96,
        height: 128,
        child: _ParticipantTile(
          key: ValueKey('strip-${participant.userId.value}'),
          participant: participant,
          scope: scope,
          fit: CallVideoFit.cover,
          compact: true,
          onTap: () => onSelectVideo(participant.userId),
        ),
      );
      if (!floating) return tile;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: tile,
      );
    }

    return SizedBox(
      height: 136,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (var i = 0; i < video.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              videoTile(video[i]),
            ],
            if (video.isNotEmpty && audioOnly.isNotEmpty)
              const SizedBox(width: 8),
            for (var i = 0; i < audioOnly.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _AudioOnlyAvatar(
                key: ValueKey('strip-audio-${audioOnly[i].userId.value}'),
                participant: audioOnly[i],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AudioOnlyRow extends StatelessWidget {
  const _AudioOnlyRow({required this.participants});

  final List<CallParticipant> participants;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 136,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (var i = 0; i < participants.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _AudioOnlyAvatar(
                key: ValueKey('grid-audio-${participants[i].userId.value}'),
                participant: participants[i],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 1 / 2 / 2×2 fill grid of camera-on tiles. Every cell stays in the tree.
class _VideoFillGrid extends StatelessWidget {
  const _VideoFillGrid({
    required this.participants,
    required this.scope,
    required this.onSelect,
  });

  final List<CallParticipant> participants;
  final CallScope scope;
  final ValueChanged<UserId> onSelect;

  @override
  Widget build(BuildContext context) {
    const padding = 8.0;
    const spacing = 8.0;
    final count = participants.length;
    if (count == 0) return const SizedBox.expand();

    Widget tile(CallParticipant participant) {
      return _ParticipantTile(
        key: ValueKey('grid-${participant.userId.value}'),
        participant: participant,
        scope: scope,
        fit: CallVideoFit.cover,
        onTap: () => onSelect(participant.userId),
      );
    }

    if (count == 1) {
      return Padding(
        padding: const EdgeInsets.all(padding),
        child: tile(participants.first),
      );
    }

    if (count == 2) {
      return Padding(
        padding: const EdgeInsets.all(padding),
        child: Column(
          children: [
            Expanded(child: tile(participants[0])),
            const SizedBox(height: spacing),
            Expanded(child: tile(participants[1])),
          ],
        ),
      );
    }

    // 3–4: 2×2 (bottom-right empty when only three).
    CallParticipant? at(int index) =>
        index < participants.length ? participants[index] : null;

    Widget cell(CallParticipant? participant) {
      if (participant == null) return const SizedBox.expand();
      return tile(participant);
    }

    return Padding(
      padding: const EdgeInsets.all(padding),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: cell(at(0))),
                const SizedBox(width: spacing),
                Expanded(child: cell(at(1))),
              ],
            ),
          ),
          const SizedBox(height: spacing),
          Expanded(
            child: Row(
              children: [
                Expanded(child: cell(at(2))),
                const SizedBox(width: spacing),
                Expanded(child: cell(at(3))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ControlBar extends ConsumerWidget {
  const _ControlBar({
    required this.scope,
    required this.state,
    required this.claim,
    required this.baseId,
    required this.showToggles,
    this.overVideo = false,
  });

  final CallScope scope;
  final CallState state;
  final LockedCall? claim;
  final String baseId;
  final bool showToggles;
  final bool overVideo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final controller = ref.read(callControllerProvider(scope).notifier);

    Widget toggleButton({
      Key? key,
      required IconData icon,
      required String tooltip,
      required VoidCallback? onPressed,
      required bool toggled,
    }) {
      final button = overVideo
          ? IconButton.filledTonal(
              key: key,
              icon: Icon(icon),
              tooltip: tooltip,
              onPressed: onPressed,
            )
          : IconButton(
              key: key,
              icon: Icon(icon),
              tooltip: tooltip,
              onPressed: onPressed,
            );
      return Semantics(
        toggled: toggled,
        button: true,
        child: button,
      );
    }

    final bar = Padding(
      padding: EdgeInsets.fromLTRB(8, 4, 8, overVideo ? 8 : 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          if (showToggles) ...[
            toggleButton(
              icon: state.isMuted ? Icons.mic_off : Icons.mic,
              tooltip: state.isMuted ? 'Unmute' : 'Mute',
              toggled: state.isMuted,
              onPressed: () {
                unawaited(controller.toggleMute());
              },
            ),
            toggleButton(
              icon: state.isSpeakerOn ? Icons.volume_up : Icons.volume_down,
              tooltip: state.isSpeakerOn ? 'Speaker on' : 'Speaker off',
              toggled: state.isSpeakerOn,
              onPressed: () {
                unawaited(controller.toggleSpeaker());
              },
            ),
            toggleButton(
              key: const Key('call-camera'),
              icon: state.isCameraOn ? Icons.videocam : Icons.videocam_off,
              tooltip: 'Camera',
              toggled: state.isCameraOn,
              onPressed: state.isCameraChanging
                  ? null
                  : () {
                      unawaited(controller.toggleCamera());
                    },
            ),
            if (state.isCameraOn)
              overVideo
                  ? IconButton.filledTonal(
                      icon: const Icon(Icons.cameraswitch),
                      tooltip: 'Flip camera',
                      onPressed: () {
                        unawaited(controller.switchCamera());
                      },
                    )
                  : IconButton(
                      icon: const Icon(Icons.cameraswitch),
                      tooltip: 'Flip camera',
                      onPressed: () {
                        unawaited(controller.switchCamera());
                      },
                    ),
            if (claim == null && state.callId != null)
              overVideo
                  ? IconButton.filledTonal(
                      key: const Key('call-ring'),
                      icon: const Icon(Icons.notifications_active),
                      tooltip: 'Ring',
                      onPressed: () {
                        final callId = state.callId;
                        if (callId == null) return;
                        unawaited(
                          RingSheet.show(
                            context,
                            RingScope(
                              baseId: BaseId(baseId),
                              callId: callId,
                            ),
                          ),
                        );
                      },
                    )
                  : IconButton(
                      key: const Key('call-ring'),
                      icon: const Icon(Icons.notifications_active),
                      tooltip: 'Ring',
                      onPressed: () {
                        final callId = state.callId;
                        if (callId == null) return;
                        unawaited(
                          RingSheet.show(
                            context,
                            RingScope(
                              baseId: BaseId(baseId),
                              callId: callId,
                            ),
                          ),
                        );
                      },
                    ),
          ],
          IconButton.filled(
            style: IconButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            icon: const Icon(Icons.call_end),
            tooltip: 'Leave',
            onPressed: () {
              unawaited(controller.leave());
            },
          ),
        ],
      ),
    );

    if (overVideo) return bar;
    return SafeArea(top: false, child: bar);
  }
}

class _ParticipantTile extends ConsumerWidget {
  const _ParticipantTile({
    super.key,
    required this.participant,
    required this.scope,
    this.fit = CallVideoFit.cover,
    this.compact = false,
    this.onTap,
  });

  final CallParticipant participant;
  final CallScope scope;
  final CallVideoFit fit;
  final bool compact;
  final VoidCallback? onTap;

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
              fit: fit,
            )
        : avatar;

    final tile = DecoratedBox(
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
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 4 : 8,
                    vertical: compact ? 2 : 6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(
                            color: presentation.nameColor,
                            fontSize: compact ? 11 : null,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      if (!compact && participant.isLocal) const Text('(you)'),
                      if (participant.isMuted)
                        Icon(
                          Icons.mic_off,
                          size: compact ? 14 : null,
                          semanticLabel: 'Muted',
                        ),
                      if (participant.isSpeaking)
                        Icon(
                          Icons.graphic_eq,
                          size: compact ? 14 : null,
                          semanticLabel: 'Speaking',
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return tile;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: tile,
      ),
    );
  }
}

class _AudioOnlyAvatar extends ConsumerWidget {
  const _AudioOnlyAvatar({
    super.key,
    required this.participant,
  });

  final CallParticipant participant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presentation = ref.watch(
      memberPresentationProvider(participant.userId.value),
    );
    final name = _participantName(presentation.nickname, participant);
    final colors = Theme.of(context).colorScheme;
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();

    return SizedBox(
      width: 72,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: participant.isSpeaking
                      ? Border.all(color: colors.primary, width: 3)
                      : null,
                ),
                child: Padding(
                  padding: EdgeInsets.all(participant.isSpeaking ? 2 : 0),
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: presentation.nameColor,
                    child: Text(initial),
                  ),
                ),
              ),
              if (participant.isMuted)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.mic_off,
                        size: 16,
                        semanticLabel: 'Muted',
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: presentation.nameColor,
              fontSize: 12,
            ),
          ),
        ],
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
