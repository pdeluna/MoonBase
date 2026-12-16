import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/presentation/unfocus_on_tap_outside.dart';
import 'package:moonbase_skeleton/core/validators.dart';
import 'package:moonbase_skeleton/features/chat/domain/chat_media_policy.dart';
import 'package:moonbase_skeleton/features/chat/domain/mentions.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_constraints.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/presentation/widgets/media_picker_sheet.dart';
import 'package:moonbase_skeleton/features/media/presentation/widgets/media_tile.dart';

/// Composer for sending a chat message.
///
/// Phase 3 (Slice A) additions:
///
/// 1. Leading attach button → opens `MediaPickerSheet`; on success the
///    picked `MediaRef` is appended to the parent-owned [stagedMedia] list
///    via [onStage]. Disabled when `stagedMedia.length == [maxMedia]`.
/// 2. Horizontal preview strip above the text field rendering each
///    `MediaTile` with a tap-target × that calls [onUnstage]. Hidden when
///    `stagedMedia` is empty so the existing text-only UX is unchanged.
/// 3. Send is enabled when `widget.canSend && (text non-empty || staged
///    non-empty) && text length ≤ kMessageMaxLen`, mirroring
///    `isValidMessageInput`.
///
/// The composer remains a "dumb tile": it never reads Riverpod state
/// directly. The picker sheet does — and that is explicitly sanctioned
/// for the foundation `media` slice (see Phase 3 architectural rule #3
/// in `docs/PHASE3_DOD_ACTION_LIST.md`).
class MessageComposer extends ConsumerStatefulWidget {
  const MessageComposer({
    super.key,
    required this.messageController,
    required this.onSendMessage,
    required this.canSend,
    required this.baseId,
    required this.stagedMedia,
    required this.onStage,
    required this.onUnstage,
    this.onStageMany,
    this.isSending = false,
    this.maxMedia = MediaConstraints.maxMediaPerMessageDefault,
    this.onOpenToybox,
    this.contextLabel,
    this.onClearContext,
    this.isEditing = false,
    this.editingHasMedia = false,
    this.dismissKeyboardOnTapOutside = true,
    this.mentionCandidates = const [],
    this.onMentionInserted,
  });

  final TextEditingController messageController;
  final VoidCallback onSendMessage;

  /// External "is the user authenticated and a base selected" predicate.
  /// Internal text+media validity is checked on top of this.
  final bool canSend;

  /// True while a video send (compress + upload + create) is in flight.
  /// Disables send and attach so a slow video upload can't accept another
  /// tap. Photo sends leave this false (pending bubble only). The text
  /// field stays enabled so typing isn't interrupted.
  final bool isSending;

  final BaseId baseId;
  final List<MediaRef> stagedMedia;
  final void Function(MediaRef) onStage;

  /// Preferred when the picker returns multiple refs (gallery). Falls back
  /// to repeated [onStage] when null.
  final void Function(List<MediaRef>)? onStageMany;
  final void Function(MediaRef) onUnstage;
  final int maxMedia;

  /// Opens the Toybox (chat games). Null hides nothing; it just disables
  /// the button.
  final VoidCallback? onOpenToybox;

  /// Optional reply/edit bar above the field ("Replying to …" /
  /// "Editing message"). Cleared via [onClearContext].
  final String? contextLabel;
  final VoidCallback? onClearContext;

  /// While true, attach and Toybox stay disabled (media never changes on
  /// edit).
  final bool isEditing;

  /// When [isEditing], whether the message already has media — empty text
  /// is then a valid caption removal. Ignored outside edit mode.
  final bool editingHasMedia;

  /// Chat turns this off while a game overlay is up, so dismissing the
  /// game does not also dismiss the keyboard.
  final bool dismissKeyboardOnTapOutside;

  /// This base's members, already excluding the signed-in user. Empty hides
  /// suggestions. The composer does not read providers itself.
  final List<MentionCandidate> mentionCandidates;

  /// Called with the uid just before `@Nickname ` is inserted.
  final ValueChanged<String>? onMentionInserted;

  static const Key contextBarKey = ValueKey('composer-context-bar');
  static const Key contextClearKey = ValueKey('composer-context-clear');

  @override
  ConsumerState<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends ConsumerState<MessageComposer> {
  @override
  void initState() {
    super.initState();
    widget.messageController.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(MessageComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messageController != widget.messageController) {
      oldWidget.messageController.removeListener(_onTextChanged);
      widget.messageController.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.messageController.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {});
  }

  bool get _hasValidInput => isValidMessageInput(
        text: widget.messageController.text,
        mediaCount: widget.isEditing
            ? (widget.editingHasMedia ? 1 : 0)
            : widget.stagedMedia.length,
      );

  /// Under the photo cap, or at the photo cap so a video can replace them
  /// (and vice versa — a staged video can be replaced by photos).
  bool get _attachEnabled {
    if (!widget.canSend || widget.isSending || widget.isEditing) return false;
    if (widget.stagedMedia.length < widget.maxMedia) return true;
    return widget.stagedMedia.every((m) => m.type == MediaType.image);
  }

  bool get _toyboxEnabled =>
      widget.canSend &&
      !widget.isSending &&
      !widget.isEditing &&
      widget.onOpenToybox != null;

  List<MentionCandidate> get _suggestions {
    if (widget.isEditing || widget.mentionCandidates.isEmpty) return const [];
    final query = activeMentionQuery(
      widget.messageController.text,
      widget.messageController.selection,
    );
    if (query == null) return const [];
    final prefix = query.text.toLowerCase();
    return [
      for (final candidate in widget.mentionCandidates)
        if (candidate.nickname.toLowerCase().startsWith(prefix)) candidate,
    ];
  }

  void _insertMention(MentionCandidate candidate) {
    final query = activeMentionQuery(
      widget.messageController.text,
      widget.messageController.selection,
    );
    if (query == null) return;
    final next = insertMention(
      text: widget.messageController.text,
      at: query.at,
      caret: widget.messageController.selection.baseOffset,
      nickname: candidate.nickname,
    );
    widget.onMentionInserted?.call(candidate.uid);
    widget.messageController.value = TextEditingValue(
      text: next.text,
      selection: TextSelection.collapsed(offset: next.caret),
    );
  }

  Future<void> _openPicker() async {
    if (!_attachEnabled) return;

    final imageCount =
        widget.stagedMedia.where((m) => m.type == MediaType.image).length;
    final hasVideo = widget.stagedMedia.any((m) => m.type == MediaType.video);
    // If a video is staged, photos will replace it — offer a full photo slot.
    final remaining = hasVideo
        ? widget.maxMedia
        : (widget.maxMedia - imageCount).clamp(0, widget.maxMedia);

    // remaining may be 0 at the photo cap — video camera/library still work;
    // gallery multi-pick returns empty when remainingSlots <= 0.
    final picked = await MediaPickerSheet.show(
      context,
      widget.baseId,
      remainingSlots: remaining,
      allowedTypes: ChatMediaPolicy.allowedTypes,
    );
    if (!mounted || picked.isEmpty) return;

    final stageMany = widget.onStageMany;
    if (stageMany != null) {
      stageMany(picked);
      return;
    }
    for (final ref in picked) {
      widget.onStage(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSend = widget.canSend && !widget.isSending && _hasValidInput;
    final fillColor = widget.canSend
        ? theme.colorScheme.surfaceContainerHighest
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_suggestions.isNotEmpty)
              TextFieldTapRegion(
                child: _MentionList(
                  suggestions: _suggestions,
                  onPick: _insertMention,
                ),
              ),
            if (widget.contextLabel != null) ...[
              _ComposerContextBar(
                key: MessageComposer.contextBarKey,
                label: widget.contextLabel!,
                onClear: widget.onClearContext,
              ),
              const SizedBox(height: 8),
            ],
            if (widget.stagedMedia.isNotEmpty && !widget.isEditing) ...[
              _StagedMediaStrip(
                staged: widget.stagedMedia,
                onUnstage: widget.onUnstage,
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                IconButton(
                  tooltip: 'Toybox',
                  icon: const Icon(Icons.casino_outlined),
                  onPressed: _toyboxEnabled ? widget.onOpenToybox : null,
                ),
                TextFieldTapRegion(
                  child: IconButton(
                    tooltip: _attachEnabled
                        ? 'Attach media'
                        : widget.isEditing
                            ? 'Attachments stay as they are while editing'
                            : widget.stagedMedia.length >= widget.maxMedia
                                ? 'Max ${widget.maxMedia} attachments'
                                : 'Select a base to attach',
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    onPressed: _attachEnabled ? _openPicker : null,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: widget.messageController,
                    enabled: widget.canSend,
                    onTapOutside: widget.dismissKeyboardOnTapOutside
                        ? unfocusOnTapOutside
                        : null,
                    decoration: InputDecoration(
                      hintText: widget.canSend
                          ? widget.isEditing
                              ? 'Edit message...'
                              : widget.stagedMedia.isEmpty
                                  ? 'Type a message...'
                                  : 'Add a caption (optional)...'
                          : 'Select a base to chat',
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: fillColor,
                    ),
                    onSubmitted: canSend ? (_) => widget.onSendMessage() : null,
                    textCapitalization: TextCapitalization.sentences,
                    maxLines: null,
                    maxLength: kMessageMaxLen,
                    buildCounter: (context,
                        {required currentLength,
                        required isFocused,
                        maxLength}) {
                      if (currentLength > kMessageMaxLen * 0.8) {
                        return Text(
                          '$currentLength/$kMessageMaxLen',
                          style: TextStyle(
                            color: theme.colorScheme.error,
                            fontSize: 12,
                          ),
                        );
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                TextFieldTapRegion(
                  child: FloatingActionButton.small(
                    onPressed: canSend ? widget.onSendMessage : null,
                    child: Icon(widget.isEditing ? Icons.check : Icons.send),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MentionList extends StatelessWidget {
  const _MentionList({required this.suggestions, required this.onPick});

  final List<MentionCandidate> suggestions;
  final ValueChanged<MentionCandidate> onPick;

  static Key keyFor(String uid) => Key('mention-suggestion-$uid');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 180),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            for (final candidate in suggestions)
              ListTile(
                key: keyFor(candidate.uid),
                dense: true,
                title: Text('@${candidate.nickname}'),
                onTap: () => onPick(candidate),
              ),
          ],
        ),
      ),
    );
  }
}

class _ComposerContextBar extends StatelessWidget {
  const _ComposerContextBar({
    super.key,
    required this.label,
    required this.onClear,
  });

  final String label;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.subdirectory_arrow_right,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onClear != null)
              IconButton(
                key: MessageComposer.contextClearKey,
                tooltip: 'Cancel',
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: onClear,
              ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal strip of staged media tiles with a per-item × to unstage.
class _StagedMediaStrip extends StatelessWidget {
  const _StagedMediaStrip({
    required this.staged,
    required this.onUnstage,
  });

  final List<MediaRef> staged;
  final void Function(MediaRef) onUnstage;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: staged.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final item = staged[i];
          return _StagedThumb(
            media: item,
            onRemove: () => onUnstage(item),
          );
        },
      ),
    );
  }
}

class _StagedThumb extends StatelessWidget {
  const _StagedThumb({required this.media, required this.onRemove});

  final MediaRef media;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        SizedBox(
          width: 72,
          height: 72,
          child: MediaTile(media: media),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: Material(
            color: Colors.black.withValues(alpha: 0.6),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
