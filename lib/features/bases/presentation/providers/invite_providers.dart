import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/invite.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/list_invites.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/get_invite_by_code.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// Provider for listing invites for a base
final baseInvitesProvider =
    FutureProvider.family<List<Invite>, String>((ref, baseId) async {
  final listInvites = ref.read(listInvitesUseCaseProvider);
  final result = await listInvites(ListInvitesParams(baseId: baseId.bid));
  return result.fold(
    (failure) => throw Exception(failure.message),
    (invites) => invites,
  );
});

/// Provider for getting invite by code
final inviteByCodeProvider =
    FutureProvider.family<Invite?, String>((ref, code) async {
  final getInviteByCode = ref.read(getInviteByCodeUseCaseProvider);
  final result = await getInviteByCode(GetInviteByCodeParams(code: code));
  return result.fold(
    (failure) => throw Exception(failure.message),
    (invite) => invite,
  );
});
