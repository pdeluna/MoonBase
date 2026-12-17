import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/leave_base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/move_off_base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';

/// Confirms leaving a base the user doesn't own, then leaves it.
///
/// On success, leaving the base you are in clears the selection and
/// last-accessed before the write, so nothing keeps listening to a base
/// you can no longer read. It does not switch to another base.
class LeaveBaseDialog extends ConsumerStatefulWidget {
  const LeaveBaseDialog({
    super.key,
    required this.baseId,
    required this.baseName,
  });

  static const needsConnectionCopy = 'You need a connection to leave this base';

  final String baseId;
  final String baseName;

  @override
  ConsumerState<LeaveBaseDialog> createState() => _LeaveBaseDialogState();
}

class _LeaveBaseDialogState extends ConsumerState<LeaveBaseDialog> {
  var _leaving = false;

  Future<void> _leave() async {
    final uid = ref.read(currentUserIdProvider);
    if (uid == null) return;
    setState(() => _leaving = true);

    final reachable = await ref.read(confirmServerReachableProvider)(
      widget.baseId.bid,
    );
    if (!mounted) return;
    final blocked = reachable.fold<Failure?>((f) => f, (_) => null);
    if (blocked != null) {
      setState(() => _leaving = false);
      final offline =
          blocked is NetworkFailure || blocked is NetworkTimeoutFailure;
      showFailureSnackBar(
        context,
        blocked,
        message: offline ? LeaveBaseDialog.needsConnectionCopy : null,
        prefix: offline ? null : "Couldn't leave base",
      );
      return;
    }

    final move = await moveOffBase(ref, baseId: widget.baseId, uid: uid);
    if (!mounted) return;
    final clearFailed = move.clearFailed;
    if (clearFailed != null) {
      setState(() => _leaving = false);
      showFailureSnackBar(context, clearFailed, prefix: "Couldn't leave base");
      return;
    }

    ref.read(haltLiveLocationProvider)(widget.baseId.bid);
    final result = await ref.read(leaveBaseUseCaseProvider)(
      LeaveBaseParams(baseId: widget.baseId.bid, userId: uid.uid),
    );
    if (!mounted) return;
    if (result.isLeft) {
      ref.read(releaseLiveLocationProvider)(widget.baseId.bid);
    }

    await result.fold(
      (failure) async {
        await restoreMoveOff(ref, move, uid);
        if (!mounted) return;
        setState(() => _leaving = false);
        showFailureSnackBar(context, failure, prefix: "Couldn't leave base");
      },
      (_) async {
        ref.invalidate(basesListProvider);
        ref.invalidate(lastAccessedBaseProvider);
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          SnackBar(content: Text('You left "${widget.baseName}"')),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Leave Base'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Leave "${widget.baseName}"?'),
          const SizedBox(height: 16),
          Text(
            "You'll stop seeing its chats, calendar and shared locations, "
            'and your shared location there is deleted. To come back, '
            "you'll need a new invite code.",
            style: TextStyle(color: colors.error),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _leaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          key: const Key('leave-base-confirm'),
          onPressed: _leaving ? null : _leave,
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          child: _leaving
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onError,
                  ),
                )
              : const Text('Leave'),
        ),
      ],
    );
  }
}
