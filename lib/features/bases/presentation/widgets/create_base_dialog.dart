import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/core/presentation/unfocus_on_tap_outside.dart';
import 'package:moonbase_skeleton/core/validators.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/create_base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';

class CreateBaseDialog extends ConsumerStatefulWidget {
  const CreateBaseDialog({super.key});

  @override
  ConsumerState<CreateBaseDialog> createState() => _CreateBaseDialogState();
}

class _CreateBaseDialogState extends ConsumerState<CreateBaseDialog> {
  final _nameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create New Base'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              onTapOutside: unfocusOnTapOutside,
              decoration: const InputDecoration(
                labelText: 'Base Name',
                hintText: 'Enter base name',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a base name';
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
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            if (_formKey.currentState!.validate()) {
              await _createBase();
            }
          },
          child: const Text('Create'),
        ),
      ],
    );
  }

  Future<void> _createBase() async {
    try {
      final currentUserId = ref.read(currentUserIdProvider);
      if (currentUserId == null) {
        throw const UnauthenticatedFailure();
      }
      final result = await ref.read(createBaseUseCaseProvider)(
        CreateBaseParams(
          name: _nameController.text.trim(),
          ownerUserId: currentUserId.uid,
        ),
      );
      final base = result.fold((failure) => throw failure, (base) => base);
      if (!mounted) return;

      ref.invalidate(basesListProvider);
      ref.read(selectedBaseProvider.notifier).state = base;
      await ref.read(baseRepositoryProvider).setLastAccessedBase(
            userId: UserId(currentUserId),
            baseId: base.id,
          );
      ref.invalidate(lastAccessedBaseProvider);
      if (!mounted) return;

      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Base created successfully!')),
      );
    } catch (e) {
      if (mounted) {
        showFailureSnackBar(context, e, prefix: 'Failed to create base');
      }
    }
  }
}
