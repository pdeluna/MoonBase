import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/call_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';

/// Live-call strip for one base. Sits under the chat app bar.
///
/// Nothing when this base has no live call and this device is not in one.
/// A live call this device has not joined shows how long ago it started and
/// a Join button that starts the join and opens the call screen. Connecting
/// shows "Connecting…", then "In call · N people" once connected.
/// Reconnecting shows "Reconnecting…". Those three show an Open button. A
/// cached feed adds [staleCopy] after [delay], the same wait the message
/// cache hint uses.
class CallBanner extends ConsumerWidget {
  const CallBanner({super.key, required this.scope});

  final CallScope scope;

  /// Matches `CachedMessagesBanner.delay`.
  static const delay = Duration(milliseconds: 400);

  static const staleCopy = 'may be out of date';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(callControllerProvider(scope));
    final feed = state.liveCall.asData?.value;
    final call = feed?.call;
    final inCall = _deviceInCall(state.session);
    if (!inCall && call == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final label = inCall ? _inCallLabel(state) : _startedLabel(call!);
    return Material(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                  ),
                ),
                if (inCall)
                  TextButton(
                    onPressed: () => context.push(callLocation(scope.id)),
                    child: const Text('Open'),
                  )
                else
                  TextButton(
                    onPressed: state.isJoining
                        ? null
                        : () {
                            unawaited(
                              ref
                                  .read(callControllerProvider(scope).notifier)
                                  .join(),
                            );
                            context.push(callLocation(scope.id));
                          },
                    child: const Text('Join'),
                  ),
              ],
            ),
            if (feed?.fromCache ?? false) const _StaleCallHint(),
          ],
        ),
      ),
    );
  }
}

bool _deviceInCall(CallSessionState session) {
  return session == CallSessionState.connecting ||
      session == CallSessionState.connected ||
      session == CallSessionState.reconnecting;
}

String _inCallLabel(CallState state) {
  if (state.session == CallSessionState.connecting) return 'Connecting…';
  if (state.session == CallSessionState.reconnecting) return 'Reconnecting…';
  return 'In call · ${state.participants.length} people';
}

String _startedLabel(Call call) {
  var minutes = DateTime.now().difference(call.createdAt).inMinutes;
  if (minutes < 0) minutes = 0;
  return 'Call in progress · started $minutes min ago';
}

/// Appears only after [CallBanner.delay], then leaves with its parent when
/// the feed is no longer from cache.
class _StaleCallHint extends StatefulWidget {
  const _StaleCallHint();

  @override
  State<_StaleCallHint> createState() => _StaleCallHintState();
}

class _StaleCallHintState extends State<_StaleCallHint> {
  Timer? _timer;
  var _visible = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(CallBanner.delay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Text(
      CallBanner.staleCopy,
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}
