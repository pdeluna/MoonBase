import 'package:flutter/material.dart';

import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_sheet_action.dart';
import 'package:moonbase_skeleton/features/reactions/domain/entities/reaction_kind.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/widgets/reaction_picker_sheet.dart';

/// One long-press sheet: reaction row on top, then Reply / Edit / Delete
/// (only the rows allowed for this message).
class MessageActionsSheet extends StatelessWidget {
  const MessageActionsSheet({
    super.key,
    this.currentReaction,
    this.showReply = true,
    this.showEdit = false,
    this.showDelete = false,
  });

  final ReactionKind? currentReaction;
  final bool showReply;
  final bool showEdit;
  final bool showDelete;

  static const Key replyKey = ValueKey('message-action-reply');
  static const Key editKey = ValueKey('message-action-edit');
  static const Key deleteKey = ValueKey('message-action-delete');

  static Future<MessageSheetAction?> show(
    BuildContext context, {
    ReactionKind? currentReaction,
    bool showReply = true,
    bool showEdit = false,
    bool showDelete = false,
  }) {
    return showModalBottomSheet<MessageSheetAction>(
      context: context,
      showDragHandle: true,
      builder: (_) => MessageActionsSheet(
        currentReaction: currentReaction,
        showReply: showReply,
        showEdit: showEdit,
        showDelete: showDelete,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ReactionPickerSheet(
              current: currentReaction,
              onSelected: (kind) =>
                  Navigator.of(context).pop(MessageSheetReact(kind)),
            ),
            if (showReply || showEdit || showDelete) ...[
              const Divider(height: 1),
              if (showReply)
                ListTile(
                  key: replyKey,
                  leading: const Icon(Icons.reply),
                  title: const Text('Reply'),
                  onTap: () =>
                      Navigator.of(context).pop(const MessageSheetReply()),
                ),
              if (showEdit)
                ListTile(
                  key: editKey,
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Edit'),
                  onTap: () =>
                      Navigator.of(context).pop(const MessageSheetEdit()),
                ),
              if (showDelete)
                ListTile(
                  key: deleteKey,
                  leading: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    'Delete',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  onTap: () =>
                      Navigator.of(context).pop(const MessageSheetDelete()),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
