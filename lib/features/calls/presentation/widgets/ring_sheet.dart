import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_sheet_rows.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/ring_sheet_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_sheet_providers.dart';

/// Who can be rung on this call, and whether a ring is still going.
///
/// Shown to anyone in the call. People already in the room are left out,
/// including the local participant. Names come from the same presentation
/// the participant rows use.
class RingSheet extends ConsumerWidget {
  const RingSheet({super.key, required this.scope});

  final RingScope scope;

  static Future<void> show(BuildContext context, RingScope scope) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => RingSheet(scope: scope),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final call =
        ref.watch(callControllerProvider(CallScope.base(scope.baseId)));
    final sheet = ref.watch(ringSheetControllerProvider(scope));
    final controller = ref.read(ringSheetControllerProvider(scope).notifier);
    final participantIds = <UserId>{
      for (final participant in call.participants) participant.userId,
    };

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: const Text('Ring everyone'),
              trailing: TextButton(
                key: const Key('ring-everyone'),
                onPressed: () => controller.ringEveryone(),
                child: const Text('Ring'),
              ),
            ),
            if (sheet.failure != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  sheet.failure!.message,
                  key: const Key('ring-sheet-failure'),
                ),
              ),
            Expanded(child: _body(ref, sheet, controller, participantIds)),
          ],
        ),
      ),
    );
  }

  Widget _body(
    WidgetRef ref,
    RingSheetState sheet,
    RingSheetController controller,
    Set<UserId> participantIds,
  ) {
    final members = sheet.members;
    final rings = sheet.rings;
    if (members.hasError) return _failure(members.error);
    if (rings.hasError) return _failure(rings.error);
    if (!members.hasValue || !rings.hasValue) {
      return const Center(
        child: CircularProgressIndicator(key: Key('ring-sheet-loading')),
      );
    }
    final rows = ringSheetRows(
      members: [
        for (final member in members.requireValue)
          RingSheetMember(
            userId: member.userId,
            nickname: ref
                .watch(memberPresentationProvider(member.userId.value))
                .nickname,
          ),
      ],
      participantIds: participantIds,
      rings: rings.requireValue,
      now: sheet.now,
    );
    return ListView(
      children: [
        for (final row in rows)
          _RingRow(
            row: row,
            unreachable: sheet.unreachable.contains(row.userId),
            onPressed: () {
              if (row.action == RingRowAction.cancel) {
                controller.cancel(row.userId);
              } else {
                controller.ringMember(row.userId);
              }
            },
          ),
      ],
    );
  }
}

Widget _failure(Object? error) {
  final message = error is Failure ? error.message : kGenericFailureCopy;
  return Center(child: Text(message, key: const Key('ring-sheet-error')));
}

class _RingRow extends ConsumerWidget {
  const _RingRow({
    required this.row,
    required this.unreachable,
    required this.onPressed,
  });

  final RingSheetRow row;
  final bool unreachable;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presentation = ref.watch(
      memberPresentationProvider(row.userId.value),
    );
    final status = row.status;
    final lines = (status == null ? 0 : 1) + (unreachable ? 1 : 0);
    return ListTile(
      key: Key('ring-row-${row.userId.value}'),
      isThreeLine: lines > 1,
      title: Text(
        row.nickname,
        style: TextStyle(color: presentation.nameColor),
      ),
      subtitle: lines == 0
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (status != null)
                  Text(status, key: Key('ring-status-${row.userId.value}')),
                if (unreachable)
                  Text(
                    "Can't ring their phone",
                    key: Key('ring-unreachable-${row.userId.value}'),
                  ),
              ],
            ),
      trailing: TextButton(
        key: Key('ring-action-${row.userId.value}'),
        onPressed: row.enabled ? onPressed : null,
        child: Text(row.action == RingRowAction.cancel ? 'Cancel' : 'Ring'),
      ),
    );
  }
}
