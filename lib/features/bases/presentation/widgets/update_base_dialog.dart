import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/core/presentation/unfocus_on_tap_outside.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/update_base.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/validators.dart';

class UpdateBaseDialog extends ConsumerStatefulWidget {
  const UpdateBaseDialog(
      {super.key, required this.baseId, required this.currentName});

  final String baseId;
  final String currentName;

  @override
  ConsumerState<UpdateBaseDialog> createState() => _UpdateBaseDialogState();
}

class _UpdateBaseDialogState extends ConsumerState<UpdateBaseDialog> {
  late final TextEditingController _nameController;
  final _formKey = GlobalKey<FormState>();
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Update Base'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              enabled: !_saving,
              onTapOutside: unfocusOnTapOutside,
              decoration: const InputDecoration(
                labelText: 'Base Name',
                hintText: 'Enter base name',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Base name is required';
                }
                if (!isValidBaseName(value.trim())) {
                  return 'Base name must be 1–32 characters';
                }
                return null;
              },
              autofocus: true,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _onSave,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }

  Future<void> _onSave() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final saved = await _updateBase();
      if (!mounted) return;
      if (!saved) {
        setState(() => _saving = false);
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Base updated successfully')),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showFailureSnackBar(context, e, prefix: 'Failed to update base');
      }
    }
  }

  /// Returns false when there is no signed-in user. Throws when the rename
  /// fails, so the dialog can stay open.
  Future<bool> _updateBase() async {
    final currentUserId = ref.read(currentUserIdProvider);
    if (currentUserId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User not authenticated')),
        );
      }
      return false;
    }

    final newName = _nameController.text.trim();
    final params = UpdateBaseParams(
      baseId: widget.baseId.bid,
      name: newName,
      requesterUserId: currentUserId.uid,
    );

    final result = await ref.read(updateBaseUseCaseProvider)(params);
    result.fold((failure) => throw failure, (_) {});

    final selected = ref.read(selectedBaseProvider);
    if (selected?.id.value == widget.baseId) {
      ref.read(selectedBaseProvider.notifier).state =
          selected!.copyWith(name: newName);
    } else if (selected == null) {
      final last = ref.read(lastAccessedBaseProvider).valueOrNull;
      if (last?.id.value == widget.baseId) {
        ref.read(selectedBaseProvider.notifier).state =
            last!.copyWith(name: newName);
      }
    }
    ref.invalidate(basesListProvider);
    ref.invalidate(lastAccessedBaseProvider);
    return true;
  }
}
