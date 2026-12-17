import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/viewmodels/sidebar_vm.dart';
import 'package:moonbase_skeleton/features/bases/presentation/viewmodels/base_tile_vm.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/create_base.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/join_base.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/update_base.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/delete_base.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/list_bases.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';
import 'package:moonbase_skeleton/core/user_color_utils.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_mute_providers.dart';

/// Provider for listing bases using domain entities.
///
/// Errors are thrown as the domain [Failure] itself (never wrapped in
/// `Exception`) so `AsyncValue.error` consumers and `catch` sites can branch
/// on the type and render `userMessage(error)`.
final basesListProvider = FutureProvider<List<Base>>((ref) async {
  final currentUserId = ref.watch(currentUserIdProvider);
  if (currentUserId == null) {
    throw const UnauthenticatedFailure();
  }

  final listBases = ref.read(listBasesUseCaseProvider);
  final result = await listBases(ListBasesParams(currentUserId.uid));

  return result.fold(
    (failure) => throw failure,
    (bases) => bases,
  );
});

/// Provider for selected base using domain entities
final selectedBaseProvider = StateProvider<Base?>((ref) => null);

/// Last-accessed value a write published before [lastAccessedBaseProvider]
/// finishes reloading.
///
/// Null means this session has not written it: readers use the future. A
/// value whose base is null was cleared, and the future's previous base must
/// not stay on screen. A value for a different signed-in user is ignored.
final lastAccessedPublishedProvider =
    StateProvider<PublishedLastAccessed?>((ref) => null);

class PublishedLastAccessed {
  const PublishedLastAccessed(this.uid, this.base);

  final String uid;
  final Base? base;
}

/// Provider that manages base selection with auto-selection of last accessed base.
/// Selection and last-accessed are only used when the base is in the current
/// user's list (no cross-user leak when switching accounts in-session).
final effectiveSelectedBaseProvider = Provider<Base?>((ref) {
  final selectedBase = ref.watch(selectedBaseProvider);
  final published = ref.watch(lastAccessedPublishedProvider);
  final basesAsync = ref.watch(basesListProvider);
  final userBases = basesAsync.valueOrNull ?? [];

  bool belongsToCurrentUser(Base? base) =>
      base != null && userBases.any((b) => b.id == base.id);

  if (belongsToCurrentUser(selectedBase)) {
    return selectedBase;
  }

  final Base? last;
  if (published != null) {
    final userId = ref.watch(currentUserIdProvider);
    last = published.uid == userId ? published.base : null;
  } else {
    last = ref.watch(lastAccessedBaseProvider).valueOrNull;
  }
  return belongsToCurrentUser(last) ? last : null;
});

/// Provider for last accessed base (scoped to current user)
final lastAccessedBaseProvider = FutureProvider<Base?>((ref) async {
  final currentUserId = ref.watch(currentUserIdProvider);
  if (currentUserId == null) return null;
  final baseRepository = ref.read(baseRepositoryProvider);
  final result =
      await baseRepository.getLastAccessedBase(UserId(currentUserId));
  return result.fold(
    (failure) => null,
    (base) => base,
  );
});

/// Provider for sidebar view model
final sidebarVmProvider = Provider<SidebarVM>((ref) {
  final basesAsync = ref.watch(basesListProvider);
  final selectedBase = ref.watch(effectiveSelectedBaseProvider);

  return basesAsync.when(
    data: (bases) => SidebarVM(
      bases: bases,
      selectedBase: selectedBase,
      isLoading: false,
      hasError: false,
      errorMessage: null,
    ),
    loading: () => SidebarVM(
      bases: [],
      selectedBase: selectedBase,
      isLoading: true,
      hasError: false,
      errorMessage: null,
    ),
    error: (error, stack) => SidebarVM(
      bases: [],
      selectedBase: selectedBase,
      isLoading: false,
      hasError: true,
      errorMessage: userMessage(error),
      error: error,
    ),
  );
});

/// Provider for base tile view models
final baseTileVmProvider = Provider.family<BaseTileVM?, String>((ref, baseId) {
  final sidebarVm = ref.watch(sidebarVmProvider);
  final currentUserId = ref.watch(currentUserIdProvider);
  final mute = ref.watch(chatMuteSettingsProvider(BaseId(baseId)));
  final ChatMuteSettings settings = mute.asData?.value ?? ChatMuteSettings.none;
  // clock.now() so fake_async tests can advance past timed mutes.
  final DateTime now = clock.now();
  final bool isChatMuted = settings.isActiveAt(now);

  // Timed mutes must clear the tile icon when they lapse without a
  // Firestore write. Forever mutes have no timer.
  Timer? expiry;
  if (isChatMuted && !settings.isForever) {
    final DateTime until = settings.mutedUntil!;
    final Duration delay = until.difference(now);
    if (!delay.isNegative) {
      expiry = Timer(delay, ref.invalidateSelf);
    }
  }
  ref.onDispose(() => expiry?.cancel());

  if (sidebarVm.isLoading || sidebarVm.hasError) return null;

  try {
    final base = sidebarVm.bases.firstWhere((b) => b.id.value == baseId);
    final isSelected = sidebarVm.selectedBase?.id == base.id;
    final isOwner =
        currentUserId != null && base.ownerUserId == currentUserId.uid;
    final avatarColor = UserColorUtils.getColorForUserId(base.id.value);

    return BaseTileVM.fromBase(
      base,
      isSelected: isSelected,
      isOwner: isOwner,
      isChatMuted: isChatMuted,
      avatarColor: avatarColor,
    );
  } catch (e) {
    return null;
  }
});

/// Provider for creating bases. Returns the created [Base] on success so callers can select it.
final createBaseProvider =
    FutureProvider.family<Base?, String>((ref, baseName) async {
  final createBase = ref.read(createBaseUseCaseProvider);
  final currentUserId = ref.read(currentUserIdProvider);

  if (currentUserId == null) {
    throw const UnauthenticatedFailure();
  }

  final result = await createBase(CreateBaseParams(
    name: baseName,
    ownerUserId: currentUserId.uid,
  ));

  return result.fold<Base?>(
    (failure) => throw failure,
    (base) => base,
  );
});

/// Provider for joining bases with invite code. Returns the joined [Base].
final joinBaseWithCodeProvider =
    FutureProvider.family<Base?, String>((ref, inviteCode) async {
  final joinBase = ref.read(joinBaseUseCaseProvider);
  final currentUserId = ref.read(currentUserIdProvider);

  if (currentUserId == null) {
    throw const UnauthenticatedFailure();
  }

  final result = await joinBase(JoinBaseParams(
    inviteCode: inviteCode,
    userId: currentUserId.uid,
  ));

  return result.fold<Base?>(
    (failure) => throw failure,
    (base) => base,
  );
});

/// Provider for updating bases
final updateBaseProvider =
    FutureProvider.family<void, UpdateBaseParams>((ref, params) async {
  final updateBase = ref.read(updateBaseUseCaseProvider);
  final currentUserId = ref.read(currentUserIdProvider);

  if (currentUserId == null) {
    throw const UnauthenticatedFailure();
  }

  final result = await updateBase(UpdateBaseParams(
    baseId: params.baseId,
    name: params.name,
    requesterUserId: currentUserId.uid,
  ));

  result.fold(
    (failure) => throw failure,
    (_) => null,
  );
});

/// Provider for deleting bases
final deleteBaseProvider =
    FutureProvider.family<void, String>((ref, baseId) async {
  final deleteBase = ref.read(deleteBaseUseCaseProvider);
  final currentUserId = ref.read(currentUserIdProvider);

  if (currentUserId == null) {
    throw const UnauthenticatedFailure();
  }

  final result = await deleteBase(DeleteBaseParams(
    baseId: baseId.bid,
    requesterUserId: currentUserId.uid,
  ));

  result.fold(
    (failure) => throw failure,
    (_) => null,
  );
});
