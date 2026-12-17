import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/delete_base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/move_off_base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';

class DeleteBaseDialog extends ConsumerStatefulWidget {
  const DeleteBaseDialog({
    super.key,
    required this.baseId,
    required this.baseName,
  });

  static const needsConnectionCopy =
      'You need a connection to delete this base';

  final String baseId;
  final String baseName;

  @override
  ConsumerState<DeleteBaseDialog> createState() => _DeleteBaseDialogState();
}

class _DeleteBaseDialogState extends ConsumerState<DeleteBaseDialog> {
  var _deleting = false;

  Future<void> _delete() async {
    final uid = ref.read(currentUserIdProvider);
    if (uid == null) return;
    setState(() => _deleting = true);

    final reachable = await ref.read(confirmServerReachableProvider)(
      widget.baseId.bid,
    );
    if (!mounted) return;
    final blocked = reachable.fold<Failure?>((f) => f, (_) => null);
    if (blocked != null) {
      setState(() => _deleting = false);
      final offline =
          blocked is NetworkFailure || blocked is NetworkTimeoutFailure;
      showFailureSnackBar(
        context,
        blocked,
        message: offline ? DeleteBaseDialog.needsConnectionCopy : null,
        prefix: offline ? null : 'Failed to delete base',
      );
      return;
    }

    final move = await moveOffBase(ref, baseId: widget.baseId, uid: uid);
    if (!mounted) return;
    final clearFailed = move.clearFailed;
    if (clearFailed != null) {
      setState(() => _deleting = false);
      showFailureSnackBar(
        context,
        clearFailed,
        prefix: 'Failed to delete base',
      );
      return;
    }

    final result = await ref.read(deleteBaseUseCaseProvider)(
      DeleteBaseParams(baseId: widget.baseId.bid, requesterUserId: uid.uid),
    );
    if (!mounted) return;

    await result.fold(
      (failure) async {
        await restoreMoveOff(ref, move, uid);
        if (!mounted) return;
        setState(() => _deleting = false);
        showFailureSnackBar(context, failure, prefix: 'Failed to delete base');
      },
      (_) async {
        ref.invalidate(basesListProvider);
        ref.invalidate(lastAccessedBaseProvider);
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          const SnackBar(content: Text('Base deleted successfully')),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete Base'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Are you sure you want to delete "${widget.baseName}"?'),
          const SizedBox(height: 16),
          Text(
            'This action cannot be undone. All data including messages, invites, and member information will be permanently deleted.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          key: const Key('delete-base-confirm'),
          onPressed: _deleting ? null : _delete,
          style: ElevatedButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          child: _deleting
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.onError,
                  ),
                )
              : const Text('Delete'),
        ),
      ],
    );
  }
}
