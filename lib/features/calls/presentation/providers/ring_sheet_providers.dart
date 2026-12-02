import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/cancel_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_everyone.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_member.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/watch_rings.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/ring_sheet_controller.dart';

/// Override at app root with a concrete repo.
final ringRepositoryProvider = Provider<RingRepository>((ref) {
  throw UnimplementedError('Provide RingRepository in app wiring');
});

final watchRingsUseCaseProvider =
    Provider((ref) => WatchRings(ref.read(ringRepositoryProvider)));

final ringMemberUseCaseProvider =
    Provider((ref) => RingMember(ref.read(ringRepositoryProvider)));

final ringEveryoneUseCaseProvider =
    Provider((ref) => RingEveryone(ref.read(ringRepositoryProvider)));

final cancelRingUseCaseProvider =
    Provider((ref) => CancelRing(ref.read(ringRepositoryProvider)));

/// Dropped when the sheet closes, which cancels the expiry timer.
final ringSheetControllerProvider = StateNotifierProvider.autoDispose
    .family<RingSheetController, RingSheetState, RingScope>(
  (ref, scope) {
    final bases = ref.read(baseRepositoryProvider);
    return RingSheetController(
      scope: scope,
      watchRings: ref.read(watchRingsUseCaseProvider),
      ringMember: ref.read(ringMemberUseCaseProvider),
      ringEveryone: ref.read(ringEveryoneUseCaseProvider),
      cancelRing: ref.read(cancelRingUseCaseProvider),
      listMembers: (baseId) => bases.listMembersForBase(baseId: baseId),
    );
  },
);
