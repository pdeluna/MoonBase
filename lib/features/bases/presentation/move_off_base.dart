import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';

/// What [moveOffBase] changed, so a failed delete or leave can put it back.
class MoveOff {
  const MoveOff({
    required this.moved,
    required this.previousSelected,
    required this.previousLastAccessed,
    this.clearFailed,
  });

  /// True when the effective base was [MoveOff]'s target and was cleared.
  final bool moved;
  final Base? previousSelected;
  final Base? previousLastAccessed;

  /// Prefs clear failed. Selection and last-accessed are already restored.
  final Failure? clearFailed;
}

Base? _publishedOrLoaded(WidgetRef ref, String uid) {
  final published = ref.read(lastAccessedPublishedProvider);
  if (published != null && published.uid == uid) return published.base;
  return ref.read(lastAccessedBaseProvider).valueOrNull;
}

/// Clears the current base before delete or leave.
///
/// If the effective base is [baseId], selection becomes null and
/// last-accessed is cleared in memory and in prefs, in that order, so
/// listeners detach before the documents disappear. Another base is not
/// chosen. If the effective base is some other base, nothing moves.
Future<MoveOff> moveOffBase(
  WidgetRef ref, {
  required String baseId,
  required String uid,
}) async {
  final previousSelected = ref.read(selectedBaseProvider);
  final previousLastAccessed = _publishedOrLoaded(ref, uid);
  final current = ref.read(effectiveSelectedBaseProvider);
  if (current?.id.value != baseId) {
    return MoveOff(
      moved: false,
      previousSelected: previousSelected,
      previousLastAccessed: previousLastAccessed,
    );
  }

  ref.read(selectedBaseProvider.notifier).state = null;
  ref.read(lastAccessedPublishedProvider.notifier).state =
      PublishedLastAccessed(uid, null);
  final cleared = await ref
      .read(baseRepositoryProvider)
      .clearLastAccessedBase(userId: uid.uid);
  return cleared.fold(
    (failure) {
      _restoreMemory(ref, uid, previousSelected, previousLastAccessed);
      return MoveOff(
        moved: false,
        previousSelected: previousSelected,
        previousLastAccessed: previousLastAccessed,
        clearFailed: failure,
      );
    },
    (_) => MoveOff(
      moved: true,
      previousSelected: previousSelected,
      previousLastAccessed: previousLastAccessed,
    ),
  );
}

/// Puts back the selection and last-accessed [move] cleared.
Future<void> restoreMoveOff(WidgetRef ref, MoveOff move, String uid) async {
  if (!move.moved) return;
  _restoreMemory(ref, uid, move.previousSelected, move.previousLastAccessed);
  final previous = move.previousLastAccessed;
  if (previous == null) return;
  await ref.read(baseRepositoryProvider).setLastAccessedBase(
        userId: uid.uid,
        baseId: previous.id,
      );
}

void _restoreMemory(
  WidgetRef ref,
  String uid,
  Base? selected,
  Base? lastAccessed,
) {
  ref.read(selectedBaseProvider.notifier).state = selected;
  ref.read(lastAccessedPublishedProvider.notifier).state =
      lastAccessed == null ? null : PublishedLastAccessed(uid, lastAccessed);
}
