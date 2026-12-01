import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/call_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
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
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key, required this.baseId});

  final String baseId;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  var _popScheduled = false;

  CallScope get _scope => CallScope.base(BaseId(widget.baseId));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(callControllerProvider(_scope));
    ref.listen<CallState>(callControllerProvider(_scope), (_, next) {
      _popIfFinished(next);
    });
    _popIfFinished(state);

    final showToggles = state.session == CallSessionState.connected ||
        state.session == CallSessionState.reconnecting;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Call'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _status(state),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final participant in state.participants)
                  _ParticipantRow(participant: participant),
              ],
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
            if (state.callId != null)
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
    );
  }

  void _popIfFinished(CallState state) {
    if (_popScheduled) return;
    if (state.isJoining || state.session != CallSessionState.idle) return;
    _popScheduled = true;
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
      if (navigator.canPop()) navigator.pop();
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

class _ParticipantRow extends ConsumerWidget {
  const _ParticipantRow({required this.participant});

  final CallParticipant participant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presentation = ref.watch(
      memberPresentationProvider(participant.userId.value),
    );
    final name = _participantName(presentation.nickname, participant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: TextStyle(color: presentation.nameColor),
            ),
          ),
          if (participant.isLocal) const Text('(you)'),
          if (participant.isMuted)
            const Icon(Icons.mic_off, semanticLabel: 'Muted'),
          if (participant.isSpeaking)
            const Icon(Icons.graphic_eq, semanticLabel: 'Speaking'),
        ],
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
