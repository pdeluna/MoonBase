import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/call_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';

/// The open call for one base.
///
/// Back pops this route and leaves the call running. Only Leave hangs up.
/// Failures are shown by the chat screen, which stays mounted under the
/// route, so this screen does not listen to [CallState.lastFailure].
///
/// The route is pushed before the callable returns. "Connecting…" covers
/// both [CallState.isJoining] and [CallSessionState.connecting]. The route
/// pops once this screen has seen a join or an in-call state and then sees
/// the join finished with the session idle.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key, required this.baseId});

  final String baseId;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  var _seenLive = false;
  var _popScheduled = false;

  CallScope get _scope => CallScope.base(BaseId(widget.baseId));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(callControllerProvider(_scope));
    _note(state);
    ref.listen<CallState>(callControllerProvider(_scope), (previous, next) {
      if (previous != null) _note(previous);
      _note(next);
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

  void _note(CallState state) {
    if (state.isJoining || _inCall(state.session)) _seenLive = true;
  }

  void _popIfFinished(CallState state) {
    if (_popScheduled || !_seenLive) return;
    if (state.isJoining || state.session != CallSessionState.idle) return;
    _popScheduled = true;
    // Back uses the navigator. Pop the same way, after this frame, so a
    // failure that lands during build does not pop mid-build.
    final navigator = Navigator.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (navigator.canPop()) navigator.pop();
    });
  }
}

bool _inCall(CallSessionState session) {
  return session == CallSessionState.connecting ||
      session == CallSessionState.connected ||
      session == CallSessionState.reconnecting;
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

/// Profile nickname and colour come from `memberPresentationProvider`.
/// An empty nickname, or that provider's generated `User <id>…` fallback,
/// uses the participant's [CallParticipant.displayName] instead.
String _participantName(String nickname, CallParticipant participant) {
  final trimmed = nickname.trim();
  final generated = _generatedMemberNickname(participant.userId.value);
  final fallback = generated != null && trimmed == generated;
  if ((trimmed.isEmpty || fallback) && participant.displayName.isNotEmpty) {
    return participant.displayName;
  }
  if (trimmed.isEmpty) return participant.displayName;
  return trimmed;
}

String? _generatedMemberNickname(String userId) {
  if (userId.length < 8) return null;
  return 'User ${userId.substring(0, 8)}...';
}
