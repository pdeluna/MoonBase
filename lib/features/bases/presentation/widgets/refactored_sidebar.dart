import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/viewmodels/sidebar_vm.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/base_tile.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/create_base_dialog.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/join_base_dialog.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/leave_base_dialog.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/update_base_dialog.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/delete_base_dialog.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_mute_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_notification_providers.dart';
import 'package:moonbase_skeleton/legacy/widgets/moon_spinner.dart';

class RefactoredSidebar extends ConsumerWidget {
  const RefactoredSidebar({
    super.key,
    this.onBaseSelected,
    this.onCreateBase,
    this.onJoinBase,
  });

  final VoidCallback? onBaseSelected;
  final VoidCallback? onCreateBase;
  final VoidCallback? onJoinBase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sidebarVm = ref.watch(sidebarVmProvider);

    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
      ),
      child: Column(
        children: [
          // Safe area for status bar
          SafeArea(
            bottom: false,
            child: Container(
              height: 0,
            ),
          ),

          // Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.home_work_outlined,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'My Bases',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Switch between your bases',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onPrimaryContainer
                            .withValues(alpha: 0.8),
                      ),
                ),
              ],
            ),
          ),

          // Current Base Section
          if (sidebarVm.selectedBase != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context)
                      .colorScheme
                      .outline
                      .withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current Base',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        child: Text(
                          sidebarVm.selectedBase!.name[0].toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sidebarVm.selectedBase!.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSecondaryContainer,
                                  ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // Bases List
          Expanded(
            child: _buildBasesContent(context, ref, sidebarVm),
          ),

          // Action Buttons
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
              ),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _showCreateBaseDialog(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Create Base'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _showJoinBaseDialog(context),
                      icon: const Icon(Icons.group_add),
                      label: const Text('Join Base'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasesContent(
      BuildContext context, WidgetRef ref, SidebarVM sidebarVm) {
    if (sidebarVm.isLoading) {
      return const Center(child: MoonSpinner());
    }

    if (sidebarVm.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                'Error loading bases',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                sidebarVm.errorMessage ?? 'Unknown error',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => ref.refresh(basesListProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (sidebarVm.isEmpty) {
      return _buildEmptyState(context);
    }

    return _buildBasesList(context, ref, sidebarVm.bases);
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.home_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 24),
            Text(
              'No bases yet',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            Text(
              'Create your first base to start sharing with your circle',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBasesList(
      BuildContext context, WidgetRef ref, List<Base> bases) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: bases.length,
      itemBuilder: (context, index) {
        final base = bases[index];
        return BaseTile(
          key: ValueKey(base.id.value),
          baseId: base.id.value,
          onTap: onBaseSelected,
          onLongPress: () => _showBaseOptions(context, ref, base),
        );
      },
    );
  }

  void _showCreateBaseDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => const CreateBaseDialog(),
    );
  }

  void _showJoinBaseDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => const JoinBaseDialog(),
    );
  }

  /// Mute options for every member, then owner Update/Delete or Leave.
  /// Owners can't leave yet (ownership transfer is trigger #6).
  void _showBaseOptions(BuildContext context, WidgetRef ref, Base base) {
    final me = ref.read(currentUserIdProvider);
    final isOwner = me != null && base.ownerUserId == me.uid;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Consumer(
        builder: (context, sheetRef, _) {
          final muteAsync =
              sheetRef.watch(chatMuteSettingsProvider(base.id));
          final ChatMuteSettings mute =
              muteAsync.asData?.value ?? ChatMuteSettings.none;
          final bool muted = mute.isActiveAt(DateTime.now());

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Base Options',
                    style:
                        Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                  ),
                  const SizedBox(height: 20),
                  if (muted) ...[
                    ListTile(
                      leading: const Icon(Icons.notifications_off_outlined),
                      title: Text(_mutedStatusLabel(sheetContext, mute)),
                    ),
                    ListTile(
                      key: const Key('base-options-unmute'),
                      leading: const Icon(Icons.notifications_active_outlined),
                      title: const Text('Unmute'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(
                          _setChatMute(
                            context: context,
                            ref: ref,
                            baseId: base.id,
                            choice: ChatMuteChoice.off,
                            clearTray: false,
                          ),
                        );
                      },
                    ),
                  ] else ...[
                    const ListTile(
                      leading: Icon(Icons.notifications_off_outlined),
                      title: Text('Mute chat notifications'),
                    ),
                    ListTile(
                      key: const Key('base-options-mute-1h'),
                      title: const Text('For 1 hour'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(
                          _setChatMute(
                            context: context,
                            ref: ref,
                            baseId: base.id,
                            choice: ChatMuteChoice.hour1,
                            clearTray: true,
                          ),
                        );
                      },
                    ),
                    ListTile(
                      key: const Key('base-options-mute-2h'),
                      title: const Text('For 2 hours'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(
                          _setChatMute(
                            context: context,
                            ref: ref,
                            baseId: base.id,
                            choice: ChatMuteChoice.hour2,
                            clearTray: true,
                          ),
                        );
                      },
                    ),
                    ListTile(
                      key: const Key('base-options-mute-4h'),
                      title: const Text('For 4 hours'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(
                          _setChatMute(
                            context: context,
                            ref: ref,
                            baseId: base.id,
                            choice: ChatMuteChoice.hour4,
                            clearTray: true,
                          ),
                        );
                      },
                    ),
                    ListTile(
                      key: const Key('base-options-mute-8h'),
                      title: const Text('For 8 hours'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(
                          _setChatMute(
                            context: context,
                            ref: ref,
                            baseId: base.id,
                            choice: ChatMuteChoice.hour8,
                            clearTray: true,
                          ),
                        );
                      },
                    ),
                    ListTile(
                      key: const Key('base-options-mute-forever'),
                      title: const Text('Until I turn it back on'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(
                          _setChatMute(
                            context: context,
                            ref: ref,
                            baseId: base.id,
                            choice: ChatMuteChoice.forever,
                            clearTray: true,
                          ),
                        );
                      },
                    ),
                  ],
                  const Divider(height: 32),
                  if (isOwner) ...[
                    ListTile(
                      leading: const Icon(Icons.edit),
                      title: const Text('Update Base'),
                      subtitle: Text(
                        'Change the name and description of "${base.name}"',
                      ),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _showUpdateDialog(context, base);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.delete, color: Colors.red),
                      title: const Text(
                        'Delete Base',
                        style: TextStyle(color: Colors.red),
                      ),
                      subtitle: const Text(
                        'Permanently delete this base and all its data',
                      ),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _showDeleteDialog(context, base);
                      },
                    ),
                  ] else
                    ListTile(
                      key: const Key('base-options-leave'),
                      leading: const Icon(Icons.logout, color: Colors.red),
                      title: const Text(
                        'Leave Base',
                        style: TextStyle(color: Colors.red),
                      ),
                      subtitle: Text(
                        'Leave "${base.name}" and delete your shared location there',
                      ),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _showLeaveDialog(context, base);
                      },
                    ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _mutedStatusLabel(BuildContext context, ChatMuteSettings mute) {
    if (mute.isForever) return 'Muted';
    final DateTime? until = mute.mutedUntil;
    if (until == null) return 'Muted';
    final String time = TimeOfDay.fromDateTime(until).format(context);
    return 'Muted until $time';
  }

  Future<void> _setChatMute({
    required BuildContext context,
    required WidgetRef ref,
    required BaseId baseId,
    required ChatMuteChoice choice,
    required bool clearTray,
  }) async {
    final result = await ref.read(chatMuteRepositoryProvider).setMute(
          baseId: baseId,
          choice: choice,
        );
    if (clearTray && result.isRight) {
      await ref.read(chatNotificationTrayProvider).clearBase(baseId.value);
    }
    if (!context.mounted) return;
    result.match(
      (Failure failure) => showFailureSnackBar(context, failure),
      (_) {},
    );
  }

  void _showUpdateDialog(BuildContext context, Base base) {
    showDialog<void>(
      context: context,
      builder: (context) => UpdateBaseDialog(
        baseId: base.id.value,
        currentName: base.name,
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, Base base) {
    showDialog<void>(
      context: context,
      builder: (context) => DeleteBaseDialog(
        baseId: base.id.value,
        baseName: base.name,
      ),
    );
  }

  void _showLeaveDialog(BuildContext context, Base base) {
    showDialog<void>(
      context: context,
      builder: (context) => LeaveBaseDialog(
        baseId: base.id.value,
        baseName: base.name,
      ),
    );
  }
}
