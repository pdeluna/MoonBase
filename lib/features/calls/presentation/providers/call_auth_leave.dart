import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';

/// Leaves the media session when the signed-in user goes away or changes.
///
/// Watched once from `App`. `listen`, not `watch`: this body must not re-run
/// on auth changes, or the remembered uid is lost. Loading and error are
/// not a signed-out user. [currentUserProvider] does not flatten them to
/// null, and a sign-in writes loading before the next user.
final callAuthLeaveProvider = Provider<void>((ref) {
  var signedInId = ref.read(currentUserProvider).asData?.value?.id;

  ref.listen<AsyncValue<User?>>(currentUserProvider, (_, next) {
    if (next is! AsyncData<User?>) return;
    final nextId = next.value?.id;
    final previousId = signedInId;
    signedInId = nextId;
    if (previousId == null || previousId == nextId) return;
    unawaited(ref.read(leaveCallUseCaseProvider)(const NoParams()));
  });
});
