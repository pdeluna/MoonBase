import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Unsent composer state for one base.
///
/// Held in memory only. An app kill drops it. Staged photos are not part of
/// this: leaving the chat still discards them.
@immutable
class ChatDraft {
  const ChatDraft({
    this.text = '',
    this.mentionUids = const [],
    this.replyToId,
  });

  /// Composer text, untrimmed, so the caret can sit inside it.
  final String text;

  /// Uids chosen from @-suggestions and still recorded for this draft.
  final List<String> mentionUids;

  /// Id of the message being replied to. Null when the composer is not replying.
  final String? replyToId;

  bool get isEmpty => text.isEmpty && mentionUids.isEmpty && replyToId == null;

  @override
  bool operator ==(Object other) =>
      other is ChatDraft &&
      other.text == text &&
      other.replyToId == replyToId &&
      listEquals(other.mentionUids, mentionUids);

  @override
  int get hashCode => Object.hash(text, replyToId, Object.hashAll(mentionUids));
}

/// One [ChatDraft] per base id. Not autoDispose: it has to outlive the chat
/// screen when the user changes tabs.
///
/// The chat screen reads a base once, with `ref.read`, and writes on change.
/// Watching this would rebuild the composer on every keystroke and move the caret.
class ChatDrafts extends StateNotifier<Map<String, ChatDraft>> {
  ChatDrafts() : super(const {});

  /// The draft for [baseId], or an empty one when nothing is stored.
  ChatDraft read(String baseId) => state[baseId] ?? const ChatDraft();

  /// Stores [draft] for [baseId]. An empty draft removes the entry.
  void write(String baseId, ChatDraft draft) {
    final current = state[baseId] ?? const ChatDraft();
    if (current == draft) return;
    final next = Map<String, ChatDraft>.of(state);
    if (draft.isEmpty) {
      next.remove(baseId);
    } else {
      next[baseId] = draft;
    }
    state = next;
  }

  /// Drops the draft for [baseId].
  void clear(String baseId) => write(baseId, const ChatDraft());
}

final chatDraftsProvider =
    StateNotifierProvider<ChatDrafts, Map<String, ChatDraft>>(
  (ref) => ChatDrafts(),
);
