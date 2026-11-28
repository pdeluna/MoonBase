import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';

/// App-bar action that starts or rejoins this base's call and opens it.
///
/// Disabled while a join is in flight. The route is pushed before the
/// callable returns, so the call screen is on screen while the session is
/// still idle.
class CallStartButton extends ConsumerWidget {
  const CallStartButton({super.key, required this.scope});

  final CallScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isJoining = ref.watch(
      callControllerProvider(scope).select((state) => state.isJoining),
    );
    return IconButton(
      tooltip: 'Call',
      onPressed: isJoining
          ? null
          : () {
              unawaited(
                ref.read(callControllerProvider(scope).notifier).join(),
              );
              context.push(callLocation(scope.id));
            },
      icon: const Icon(Icons.phone),
    );
  }
}
