import 'package:moonbase_skeleton/features/reactions/domain/entities/reaction_kind.dart';

/// Result of the long-press message actions sheet.
sealed class MessageSheetAction {
  const MessageSheetAction();
}

final class MessageSheetReact extends MessageSheetAction {
  const MessageSheetReact(this.kind);
  final ReactionKind kind;
}

final class MessageSheetReply extends MessageSheetAction {
  const MessageSheetReply();
}

final class MessageSheetEdit extends MessageSheetAction {
  const MessageSheetEdit();
}

final class MessageSheetDelete extends MessageSheetAction {
  const MessageSheetDelete();
}
