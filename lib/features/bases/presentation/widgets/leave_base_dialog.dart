import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/leave_base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';

/// Confirms leaving a base the user doesn't own, then leaves it.
///
/// On success it moves the user to another of their bases (if any) before
/// the base list reloads, so nothing keeps listening to a base they can no
/// longer read.
class LeaveBaseDialog extends ConsumerStatefulWidget {
  const LeaveBaseDialog({
    super.key,
    required this.baseId,
    required this.baseName,
  });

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

    final result = await ref.read(leaveBaseUseCaseProvider)(
      LeaveBaseParams(baseId: widget.baseId.bid, userId: uid.uid),
    );
    if (!mounted) return;

    result.fold(
      (failure) {
        setState(() => _leaving = false);
        showFailureSnackBar(context, failure, prefix: "Couldn't leave base");
      },
      (_) {
        _moveOffLeftBase(uid);
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          SnackBar(content: Text('You left "${widget.baseName}"')),
        );
      },
    );
  }

  /// If the user was in the base they left, selects (and remembers) another
  /// of their bases, or none. Leaving some other base keeps them where they
  /// are.
  void _moveOffLeftBase(String uid) {
    final current = ref.read(effectiveSelectedBaseProvider);
    if (current?.id.value == widget.baseId) {
      final others = (ref.read(basesListProvider).valueOrNull ?? const [])
          .where((base) => base.id.value != widget.baseId)
          .toList();
      final next = others.isEmpty ? null : others.first;
      ref.read(selectedBaseProvider.notifier).state = next;
      if (next != null) {
        ref.read(baseRepositoryProvider).setLastAccessedBase(
              userId: UserId(uid),
              baseId: next.id,
            );
      }
      ref.invalidate(lastAccessedBaseProvider);
    }
    ref.invalidate(basesListProvider);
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
