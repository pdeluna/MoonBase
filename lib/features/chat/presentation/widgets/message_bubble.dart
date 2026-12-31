import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/core/user_color_utils.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/mentions.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_row_tile.dart';
import 'package:moonbase_skeleton/features/chat/presentation/reply_preview.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_card.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_actions_sheet.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_sheet_action.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/presentation/widgets/media_preview.dart';
import 'package:moonbase_skeleton/features/media/presentation/widgets/media_tile.dart';
import 'package:moonbase_skeleton/features/reactions/domain/entities/reaction_group.dart';
import 'package:moonbase_skeleton/features/reactions/domain/entities/reaction_kind.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/widgets/reaction_chip_row.dart';

/// Maximum width the media stack inside a chat bubble can occupy, in
/// logical pixels. Keeps grids on phones from going edge-to-edge and
/// matches the Phase 3 DoD constraint (Section 1.3.3).
const double _kBubbleMediaMaxWidth = 240;

/// Renders one chat message.
///
/// Pending-send affordances (bug B-c) key off `message.syncStatus`:
/// `uploading` / `localOnly` show a small spinner + "Sending…" under the
/// bubble; `failed` shows a warning flag + "Not sent · Tap to resend" and
/// the whole bubble becomes tappable ([onRetry]) with a dismiss ([onDiscard]).
///
/// Long-press on a synced bubble opens [MessageActionsSheet] (reactions +
/// Reply / Edit / Delete as allowed). Pending/failed keep retry/discard only.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.currentUserId,
    this.senderNickname,
    this.senderColor,
    this.onRetry,
    this.onDiscard,
    this.onCancel,
    this.cancelled = false,
    this.reactions,
    this.onReact,
    this.onReply,
    this.onEdit,
    this.onDelete,
    this.canEdit = false,
    this.canDelete = false,
    this.replyTo,
    this.replyToAuthorName,
    this.gallery = const [],
    this.openLink,
    this.locationPlace,
    this.onOpenLocation,
    this.mentions = const [],
  });

  final Message message;
  final String? currentUserId;
  final String? senderNickname;
  final Color? senderColor;

  /// Invoked when a `failed` bubble is tapped. Ignored for other statuses.
  final VoidCallback? onRetry;

  /// Invoked when the dismiss affordance on a `failed` bubble is tapped.
  final VoidCallback? onDiscard;

  /// Invoked when the upload-cancel cross is tapped.
  final VoidCallback? onCancel;

  /// True when this failed send was cancelled by the user.
  final bool cancelled;

  /// Chip-row model for this message (null/empty ⇒ no row).
  final ReactionGroup? reactions;

  /// Emitted with the kind picked from the long-press sheet or a tapped
  /// chip. Null disables reacting.
  final ValueChanged<ReactionKind>? onReact;

  /// Reply / Edit / Delete from the actions sheet. Null hides that row
  /// (and Reply is shown when non-null).
  final VoidCallback? onReply;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// Whether Edit / Delete rows appear (Reply appears when [onReply] is set).
  final bool canEdit;
  final bool canDelete;

  /// Photos and videos the preview can swipe, oldest first. Empty opens
  /// this message's attachment on its own.
  final List<MediaRef> gallery;

  /// Opens an http or https URL. Defaults to the external browser.
  final Future<bool> Function(Uri uri)? openLink;

  /// Nearest place for [Message.location]. Null when the index has none.
  final String? locationPlace;

  /// Opens the Location tab on this message's point.
  final VoidCallback? onOpenLocation;

  /// Current nicknames for [Message.mentionUids]. A uid missing here stays
  /// plain text.
  final List<MentionCandidate> mentions;

  /// Original message for the reply quote (null → deleted fallback).
  final Message? replyTo;
  final String? replyToAuthorName;

  /// Stable keys for tests and the device runbook.
  static Key pendingKey(String id) => ValueKey('pending-$id');
  static Key failedKey(String id) => ValueKey('failed-$id');
  static Key discardKey(String id) => ValueKey('discard-$id');
  static Key uploadRingKey(String id) => ValueKey('upload-ring-$id');
  static Key cancelUploadKey(String id) => ValueKey('cancel-upload-$id');
  static Key editedKey(String id) => ValueKey('edited-$id');
  static Key replyQuoteKey(String id) => ValueKey('reply-quote-$id');

  /// Card title when the offline place index has no name for the point.
  static const locationFallbackTitle = 'Shared location';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isMine =
        currentUserId != null && currentUserId == message.userId.value;
    final nameColor =
        senderColor ?? UserColorUtils.getColorForUserId(message.userId.value);
    final nickname =
        (senderNickname?.isNotEmpty ?? false) ? senderNickname! : 'Unknown';
    final displayName = nickname;
    final initial =
        nickname == 'Unknown' ? '?' : nickname.substring(0, 1).toUpperCase();

    final hasText = message.content.isNotEmpty;
    final hasMedia = message.media.isNotEmpty;
    final isFailed = message.syncStatus == SyncStatus.failed;
    final isSending = message.syncStatus == SyncStatus.uploading ||
        message.syncStatus == SyncStatus.localOnly;
    final canReact = onReact != null && !message.isPending;
    final canOpenSheet = !message.isPending &&
        (canReact ||
            onReply != null ||
            (canEdit && onEdit != null) ||
            (canDelete && onDelete != null));
    final group = reactions ?? ReactionGroup.empty;
    final showQuote = message.replyToId != null;

    Future<void> openSheet() async {
      final action = await MessageActionsSheet.show(
        context,
        currentReaction: group.mine,
        showReply: onReply != null,
        showEdit: canEdit && onEdit != null,
        showDelete: canDelete && onDelete != null,
      );
      if (action == null) return;
      switch (action) {
        case MessageSheetReact(:final kind):
          onReact?.call(kind);
        case MessageSheetReply():
          onReply?.call();
        case MessageSheetEdit():
          onEdit?.call();
        case MessageSheetDelete():
          onDelete?.call();
      }
    }

    final body = Column(
      crossAxisAlignment:
          isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          displayName,
          style: theme.textTheme.labelSmall?.copyWith(
            color: nameColor,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Column(
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showQuote)
              Opacity(
                opacity: isSending ? 0.6 : 1,
                child: _ReplyQuote(
                  key: replyQuoteKey(message.id.value),
                  // No author line when the original is gone — only the
                  // deleted-body copy.
                  authorName:
                      replyTo == null ? null : (replyToAuthorName ?? 'Unknown'),
                  body: replyBodyPreview(replyTo),
                  alignEnd: isMine,
                  scheme: scheme,
                  theme: theme,
                ),
              ),
            if (showQuote && (hasMedia || hasText)) const SizedBox(height: 4),
            if (hasMedia) ...[
              _sendingMedia(
                isSending: isSending,
                messageId: message.id.value,
                media: message.media,
                gallery: gallery,
                onCancel: onCancel,
              ),
              if (hasText) const SizedBox(height: 6),
            ],
            if (message.location != null)
              Opacity(
                opacity: isSending ? 0.6 : 1,
                child: _LocationCard(
                  location: message.location!,
                  place: locationPlace,
                  onOpen: onOpenLocation,
                  color: isMine ? scheme.onPrimaryContainer : scheme.onSurface,
                  background: isMine
                      ? scheme.primaryContainer.withValues(alpha: 0.6)
                      : scheme.surfaceContainerLow,
                ),
              )
            else if (hasText)
              Opacity(
                opacity: isSending ? 0.6 : 1,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isMine
                        ? scheme.primaryContainer.withValues(alpha: 0.6)
                        : scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: isFailed
                        ? Border.all(color: scheme.error, width: 1)
                        : null,
                  ),
                  child: message.game != null
                      ? GameCard(
                          game: message.game!,
                          textColor: isMine
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        )
                      : _MessageText(
                          text: message.content,
                          mentions: mentions,
                          currentUserId: currentUserId,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isMine
                                ? scheme.onPrimaryContainer
                                : scheme.onSurface,
                            height: 1.35,
                          ),
                          openLink: openLink ?? _openMessageLink,
                        ),
                ),
              ),
          ],
        ),
        if (!message.isPending && !group.isEmpty)
          ReactionChipRow(
            group: group,
            alignEnd: isMine,
            onTap: canReact ? onReact : null,
          ),
        if (isSending)
          _SendingStatus(
            key: pendingKey(message.id.value),
            theme: theme,
            messageId: message.id.value,
            isVideo: message.media.any((m) => m.type == MediaType.video),
            hasMedia: hasMedia,
          ),
        if (message.editedAt != null && !message.isPending)
          _EditedStatus(
            key: editedKey(message.id.value),
            theme: theme,
          ),
        if (isFailed)
          _FailedStatus(
            key: failedKey(message.id.value),
            discardKey: discardKey(message.id.value),
            onDiscard: onDiscard,
            cancelled: cancelled,
            theme: theme,
          ),
      ],
    );

    // Key lives on the MessageBubble instance from the list parent — do not
    // also key RepaintBoundary with the same ValueKey (ambiguous finders).
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Row(
          mainAxisAlignment:
              isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (isMine) const SizedBox(width: 48),
            if (!isMine) _Avatar(initial: initial, color: nameColor),
            if (!isMine) const SizedBox(width: 12),
            Flexible(
              child: Semantics(
                button: isFailed,
                label: isFailed ? 'Message not sent. Tap to resend.' : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: isFailed ? onRetry : null,
                  onLongPress: canOpenSheet ? openSheet : null,
                  child: body,
                ),
              ),
            ),
            if (!isMine) const SizedBox(width: 48),
            if (isMine) const SizedBox(width: 12),
            if (isMine) _Avatar(initial: initial, color: nameColor),
          ],
        ),
      ),
    );
  }
}

class _ReplyQuote extends StatelessWidget {
  const _ReplyQuote({
    super.key,
    required this.authorName,
    required this.body,
    required this.alignEnd,
    required this.scheme,
    required this.theme,
  });

  /// Null when the original message is missing — only [body] is shown.
  final String? authorName;
  final String body;
  final bool alignEnd;
  final ColorScheme scheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: _kBubbleMediaMaxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(6),
          border: Border(
            left: BorderSide(color: scheme.primary, width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (authorName != null)
              Text(
                authorName!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            Text(
              body,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

Widget _sendingMedia({
  required bool isSending,
  required String messageId,
  required List<MediaRef> media,
  required List<MediaRef> gallery,
  VoidCallback? onCancel,
}) {
  return Stack(
    alignment: Alignment.center,
    children: [
      Opacity(
        opacity: isSending ? 0.6 : 1,
        child: _MessageMediaStack(media: media, gallery: gallery),
      ),
      if (isSending)
        _MediaUploadRing(messageId: messageId, onCancel: onCancel),
    ],
  );
}

class _MediaUploadRing extends ConsumerWidget {
  const _MediaUploadRing({required this.messageId, this.onCancel});

  final String messageId;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(
      uploadProgressProvider.select((entries) => entries[messageId]),
    );
    if (progress == null) return const SizedBox.shrink();
    return SizedBox(
      width: 48,
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              key: MessageBubble.uploadRingKey(messageId),
              width: 44,
              height: 44,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0x99000000),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: CircularProgressIndicator(
                    value: progress.fraction,
                    strokeWidth: 3,
                    color: Colors.white,
                    backgroundColor: Colors.white24,
                  ),
                ),
              ),
            ),
          ),
          if (progress.canCancel)
            Semantics(
              button: true,
              label: 'Cancel upload',
              child: IconButton(
                key: MessageBubble.cancelUploadKey(messageId),
                tooltip: 'Cancel upload',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                onPressed: onCancel,
                icon: const Icon(Icons.close, size: 18, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

class _SendingStatus extends StatelessWidget {
  const _SendingStatus({
    super.key,
    required this.theme,
    required this.messageId,
    required this.isVideo,
    required this.hasMedia,
  });

  final ThemeData theme;
  final String messageId;
  final bool isVideo;
  final bool hasMedia;

  @override
  Widget build(BuildContext context) {
    if (!hasMedia) {
      return _SendingStatusRow(
        theme: theme,
        label: 'Sending…',
        showSpinner: true,
      );
    }
    return _MediaSendingStatus(
      theme: theme,
      messageId: messageId,
      isVideo: isVideo,
    );
  }
}

class _MediaSendingStatus extends ConsumerWidget {
  const _MediaSendingStatus({
    required this.theme,
    required this.messageId,
    required this.isVideo,
  });

  final ThemeData theme;
  final String messageId;
  final bool isVideo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(
      uploadProgressProvider.select((entries) => entries[messageId]),
    );
    if (progress == null) {
      return _SendingStatusRow(
        theme: theme,
        label: isVideo ? 'Sending video…' : 'Sending…',
        showSpinner: true,
      );
    }
    final percent = (progress.fraction * 100).floor();
    final label = isVideo
        ? (progress.phase == MediaUploadPhase.preparing
            ? 'Preparing video… $percent%'
            : 'Sending video… $percent%')
        : 'Sending… $percent%';
    return Semantics(
      value: '$percent%',
      child: _SendingStatusRow(
        theme: theme,
        label: label,
        showSpinner: false,
      ),
    );
  }
}

class _SendingStatusRow extends StatelessWidget {
  const _SendingStatusRow({
    required this.theme,
    required this.label,
    required this.showSpinner,
  });

  final ThemeData theme;
  final String label;
  final bool showSpinner;

  @override
  Widget build(BuildContext context) {
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSpinner) ...[
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _EditedStatus extends StatelessWidget {
  const _EditedStatus({super.key, required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        'edited',
        style: theme.textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _FailedStatus extends StatelessWidget {
  const _FailedStatus({
    super.key,
    required this.discardKey,
    required this.onDiscard,
    required this.cancelled,
    required this.theme,
  });

  final Key discardKey;
  final VoidCallback? onDiscard;
  final bool cancelled;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color = cancelled
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            cancelled
                ? 'Cancelled · Tap to resend'
                : 'Not sent · Tap to resend',
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (onDiscard != null) ...[
            const SizedBox(width: 4),
            InkWell(
              key: discardKey,
              customBorder: const CircleBorder(),
              onTap: onDiscard,
              child: Tooltip(
                message: 'Discard message',
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.close, size: 14, color: color),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Renders 1–4 `MediaRef`s as a tap-to-preview tile (single item) or a
/// 2-column grid (2–4 items), constrained to [_kBubbleMediaMaxWidth] so
/// bubbles never spill across the screen on phones.
class _MessageMediaStack extends StatelessWidget {
  const _MessageMediaStack({required this.media, required this.gallery});

  final List<MediaRef> media;
  final List<MediaRef> gallery;

  @override
  Widget build(BuildContext context) {
    if (media.isEmpty) return const SizedBox.shrink();

    if (media.length == 1) {
      final only = media.first;
      return ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: _kBubbleMediaMaxWidth,
          maxHeight: _kBubbleMediaMaxWidth,
        ),
        child: AspectRatio(
          aspectRatio: 1,
          child: MediaTile(
            media: only,
            onTap: () => MediaPreview.open(context, only, gallery: gallery),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _kBubbleMediaMaxWidth),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
        ),
        itemCount: media.length,
        itemBuilder: (context, i) {
          final m = media[i];
          return MediaTile(
            media: m,
            onTap: () => MediaPreview.open(context, m, gallery: gallery),
          );
        },
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initial, required this.color});

  final String initial;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: CircleAvatar(
        radius: 16,
        backgroundColor: color,
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Opens [uri] in the external browser. Only http and https are linked.
Future<bool> _openMessageLink(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

final RegExp _httpUrl = RegExp(
  r'https?:\/\/[^\s<>]+',
  caseSensitive: false,
);

final RegExp _urlTrailing = RegExp(r'[.,;:!?)\]]+$');

class _Piece {
  const _Piece(this.text, this.uri);

  final String text;
  final Uri? uri;
}

List<_Piece> _linkPieces(String text) {
  final pieces = <_Piece>[];
  var start = 0;
  for (final match in _httpUrl.allMatches(text)) {
    if (match.start > start) {
      pieces.add(_Piece(text.substring(start, match.start), null));
    }
    final raw = match.group(0)!;
    final trimmed = raw.replaceFirst(_urlTrailing, '');
    final uri = Uri.tryParse(trimmed);
    final scheme = uri?.scheme;
    if (uri == null ||
        trimmed.isEmpty ||
        (scheme != 'http' && scheme != 'https') ||
        !uri.hasAuthority) {
      pieces.add(_Piece(raw, null));
    } else {
      pieces.add(_Piece(trimmed, uri));
      final trailing = raw.substring(trimmed.length);
      if (trailing.isNotEmpty) pieces.add(_Piece(trailing, null));
    }
    start = match.end;
  }
  if (start < text.length) {
    pieces.add(_Piece(text.substring(start), null));
  }
  return pieces;
}

/// Message text with http and https URLs as tappable links.
class _MessageText extends StatefulWidget {
  const _MessageText({
    required this.text,
    required this.style,
    required this.openLink,
    this.mentions = const [],
    this.currentUserId,
  });

  final String text;
  final TextStyle? style;
  final Future<bool> Function(Uri uri) openLink;
  final List<MentionCandidate> mentions;
  final String? currentUserId;

  @override
  State<_MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<_MessageText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _dropRecognizers();
    super.dispose();
  }

  void _dropRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _dropRecognizers();
    final mentionHits = mentionSpans(
      text: widget.text,
      mentions: widget.mentions,
    );
    final pieces = _linkPieces(widget.text);
    if (mentionHits.isEmpty && !pieces.any((piece) => piece.uri != null)) {
      return Text(
        widget.text,
        style: widget.style,
        softWrap: true,
        overflow: TextOverflow.visible,
      );
    }
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: mentionHits.isEmpty
            ? _spansFor(widget.text)
            : _spansWithMentions(mentionHits),
      ),
      softWrap: true,
      overflow: TextOverflow.visible,
    );
  }

  List<InlineSpan> _spansWithMentions(List<MentionSpan> hits) {
    final theme = Theme.of(context);
    final children = <InlineSpan>[];
    var cursor = 0;
    for (final hit in hits) {
      if (hit.start > cursor) {
        children.addAll(_spansFor(widget.text.substring(cursor, hit.start)));
      }
      final mine = hit.uid == widget.currentUserId;
      children.add(
        TextSpan(
          text: widget.text.substring(hit.start, hit.end),
          style: TextStyle(
            fontWeight: mine ? FontWeight.w800 : FontWeight.w600,
            color: mine ? theme.colorScheme.primary : null,
          ),
        ),
      );
      cursor = hit.end;
    }
    if (cursor < widget.text.length) {
      children.addAll(_spansFor(widget.text.substring(cursor)));
    }
    return children;
  }

  List<InlineSpan> _spansFor(String text) {
    return [
      for (final piece in _linkPieces(text))
        piece.uri == null
            ? TextSpan(text: piece.text)
            : TextSpan(
                text: piece.text,
                style: const TextStyle(decoration: TextDecoration.underline),
                recognizer: _recognizer(piece.uri!),
              ),
    ];
  }

  TapGestureRecognizer _recognizer(Uri uri) {
    final recognizer = TapGestureRecognizer()
      ..onTap = () => unawaited(widget.openLink(uri));
    _recognizers.add(recognizer);
    return recognizer;
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.location,
    required this.place,
    required this.onOpen,
    required this.color,
    required this.background,
  });

  static const Key cardKey = Key('location-message-card');
  static const Key openKey = Key('location-open-shared-map');
  static const openLabel = 'Show on map';

  final ChatLocation location;
  final String? place;
  final VoidCallback? onOpen;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final local = location.capturedAt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final title = place ?? MessageBubble.locationFallbackTitle;
    return Container(
      key: cardKey,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: color)),
          if (location.accuracyM > kApproxAccuracyM)
            Text(
              LocationRowTile.approxLabel,
              style: TextStyle(color: color),
            ),
          Text('Shared at $hh:$mm', style: TextStyle(color: color)),
          TextButton(
            key: openKey,
            onPressed: onOpen,
            child: const Text(openLabel),
          ),
        ],
      ),
    );
  }
}
