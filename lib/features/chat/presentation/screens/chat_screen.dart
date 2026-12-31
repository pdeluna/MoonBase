import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/platform_settings.dart';
import 'package:moonbase_skeleton/core/presentation/debug_error_details.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/domain/chat_gallery.dart';
import 'package:moonbase_skeleton/features/chat/domain/chat_media_policy.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_feed.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_freshness.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/mentions.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/delete_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/edit_message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/message_mutation_copy.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_draft.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_screen_vm_provider.dart';
import 'package:moonbase_skeleton/features/chat/presentation/viewmodels/chat_screen_vm.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/chat_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/game_stage_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/cached_messages_banner.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_stage_overlay.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/toybox_sheet.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_composer.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_bubble.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_view_providers.dart';
import 'package:moonbase_skeleton/features/profile/presentation/providers/profile_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/place_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/core/validators.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/call_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/call_banner.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/call_start_button.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';
import 'package:moonbase_skeleton/features/reactions/domain/entities/reaction_group.dart';
import 'package:moonbase_skeleton/features/reactions/domain/entities/reaction_target.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/controllers/reaction_controller.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  String? _loadedBaseId;

  /// Base whose draft is currently in [_messageController]. Null until the
  /// first open (or the frame a base switch applies the next draft).
  String? _draftBaseId;

  /// Uids recorded for the open draft. Written with the text; mentions fill
  /// this when the composer inserts one.
  final List<String> _mentionUids = <String>[];

  /// True while a programmatic controller edit must not overwrite the draft.
  bool _suppressDraftWrite = false;

  /// Parent-owned list of staged attachments; the dumb composer renders it
  /// and emits stage / unstage intents we route through here. Handed to the
  /// pending message on send (the outbox entry owns the staged keys from
  /// then on) and cleared immediately, along with the text.
  List<MediaRef> _stagedMedia = const <MediaRef>[];

  /// Reply / edit context for the composer (mutually exclusive).
  Message? _replyTo;
  Message? _editing;

  /// Gates the one-shot basesList refresh on screen entry (not every rebuild).
  bool _didRefreshBasesOnEntry = false;

  static const offlineMutationCopy =
      "You're offline. Try again when you're connected.";

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_onComposerChanged);
  }

  void _recordMention(String uid) {
    if (_editing != null || _mentionUids.contains(uid)) return;
    _mentionUids.add(uid);
  }

  List<MentionCandidate> _mentionCandidates(BaseId baseId, String? me) {
    final members = ref.watch(locationMembersProvider(baseId)).valueOrNull;
    if (members == null) return const [];
    return [
      for (final member in members)
        if (member.userId.value != me)
          MentionCandidate(
            uid: member.userId.value,
            nickname: _nicknameFor(member),
          ),
    ];
  }

  String _nicknameFor(BaseMember member) {
    final profile = ref.watch(profileProvider(member.userId)).asData?.value;
    return mentionDisplayName(
      profileNickname: profile?.nickname,
      memberNickname: member.nickname,
    );
  }

  List<MentionCandidate> _pickedCandidates(BaseId baseId) {
    final members =
        ref.read(locationMembersProvider(baseId)).valueOrNull ?? const [];
    final picked = <MentionCandidate>[];
    for (final uid in _mentionUids) {
      BaseMember? member;
      for (final candidate in members) {
        if (candidate.userId.value == uid) {
          member = candidate;
          break;
        }
      }
      if (member == null) continue;
      final profile = ref.read(profileProvider(member.userId)).asData?.value;
      picked.add(
        MentionCandidate(
          uid: uid,
          nickname: mentionDisplayName(
            profileNickname: profile?.nickname,
            memberNickname: member.nickname,
          ),
        ),
      );
    }
    return picked;
  }

  void _onComposerChanged() {
    final baseId = _draftBaseId;
    if (baseId == null) return;
    _writeDraft(baseId);
  }

  void _writeDraft(String baseId) {
    if (_suppressDraftWrite || _editing != null) return;
    ref.read(chatDraftsProvider.notifier).write(
          baseId,
          ChatDraft(
            text: _messageController.text,
            mentionUids: List<String>.unmodifiable(_mentionUids),
            replyToId: _replyTo?.id.value,
          ),
        );
  }

  void _clearDraft(String baseId) {
    ref.read(chatDraftsProvider.notifier).clear(baseId);
  }

  /// Copies [baseId]'s draft into the composer. Does not watch the store.
  void _loadDraft(String baseId) {
    if (!mounted || _editing != null) return;
    final draft = ref.read(chatDraftsProvider.notifier).read(baseId);
    _suppressDraftWrite = true;
    if (_messageController.text != draft.text) {
      _messageController.value = TextEditingValue(
        text: draft.text,
        selection: TextSelection.collapsed(offset: draft.text.length),
      );
    }
    _mentionUids
      ..clear()
      ..addAll(draft.mentionUids);
    _suppressDraftWrite = false;

    Message? reply;
    if (draft.replyToId != null) {
      final messages = ref.read(chatScreenVmProvider).messages;
      for (final message in messages) {
        if (message.id.value == draft.replyToId) {
          reply = message;
          break;
        }
      }
    }
    if (_replyTo?.id.value != reply?.id.value) {
      setState(() => _replyTo = reply);
    }
  }

  /// Attaches a restored reply once the feed contains it. Read, not watched.
  void _resolveDraftReply(List<Message> messages) {
    if (_editing != null) return;
    final baseId = _draftBaseId;
    if (baseId == null) return;
    final id = ref.read(chatDraftsProvider.notifier).read(baseId).replyToId;
    if (_replyTo?.id.value == id) return;
    Message? reply;
    if (id != null) {
      for (final message in messages) {
        if (message.id.value == id) {
          reply = message;
          break;
        }
      }
      if (reply == null) return;
    }
    final resolved = reply;
    scheduleMicrotask(() {
      if (!mounted || _editing != null) return;
      if (_replyTo?.id.value == resolved?.id.value) return;
      setState(() => _replyTo = resolved);
    });
  }

  void _scheduleDraftLoad(String baseId) {
    if (_draftBaseId == baseId) return;
    _draftBaseId = baseId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _draftBaseId != baseId || _editing != null) return;
      _loadDraft(baseId);
    });
  }

  void _clearComposerContext({bool clearText = false}) {
    final wasEditing = _editing != null;
    final baseId = _draftBaseId;
    setState(() {
      _replyTo = null;
      _editing = null;
    });
    if (wasEditing && baseId != null) {
      _loadDraft(baseId);
      return;
    }
    if (clearText) {
      _suppressDraftWrite = true;
      _messageController.clear();
      _suppressDraftWrite = false;
    }
    if (baseId != null) _writeDraft(baseId);
  }

  void _beginReply(Message message) {
    final wasEditing = _editing != null;
    final baseId = _draftBaseId;
    setState(() {
      _editing = null;
      _replyTo = message;
    });
    if (wasEditing && baseId != null) {
      final draft = ref.read(chatDraftsProvider.notifier).read(baseId);
      _suppressDraftWrite = true;
      _messageController.value = TextEditingValue(
        text: draft.text,
        selection: TextSelection.collapsed(offset: draft.text.length),
      );
      _mentionUids
        ..clear()
        ..addAll(draft.mentionUids);
      _suppressDraftWrite = false;
    }
    if (baseId != null) _writeDraft(baseId);
  }

  void _beginEdit(Message message) {
    final vm = ref.read(chatScreenVmProvider);
    if (_isOffline(vm)) {
      _showPlainSnackBar(offlineMutationCopy);
      return;
    }
    for (final m in _stagedMedia) {
      unawaited(_deleteStagedBytes(m));
    }
    setState(() {
      _replyTo = null;
      _editing = message;
      _stagedMedia = const <MediaRef>[];
    });
    // Edit text must not land in the draft. The listener sees [_editing].
    _messageController.text = message.content;
    _messageController.selection = TextSelection.collapsed(
      offset: _messageController.text.length,
    );
  }

  bool _isOffline(ChatScreenVM vm) => vm.freshness == ChatFreshness.cached;

  @override
  void dispose() {
    _messageController.removeListener(_onComposerChanged);
    _messageController.dispose();
    super.dispose();
  }

  /// Stages [picked], enforcing one-video-alone vs photos (replaces the other
  /// kind and snacks). Deletes bytes for any media dropped from the strip.
  void _stagePicked(List<MediaRef> picked) {
    if (picked.isEmpty) return;
    final result = stageExclusiveChatMedia(
      current: _stagedMedia,
      picked: picked,
    );

    setState(() => _stagedMedia = result.next);

    if (result.showAloneSnack && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(ChatMediaPolicy.videoAloneSnack)),
      );
    }

    for (final m in result.dropped) {
      unawaited(_deleteStagedBytes(m));
    }
  }

  void _stageMedia(MediaRef media) => _stagePicked([media]);

  Future<void> _deleteStagedBytes(MediaRef m) async {
    final deleteMedia = ref.read(deleteMediaUseCaseProvider);
    final result = await deleteMedia(m.storageKey);
    result.match(
      (failure) {
        if (mounted) {
          showFailureSnackBar(
            context,
            failure,
            prefix: "Couldn't remove that attachment",
          );
        }
      },
      (_) {},
    );
  }

  Future<void> _unstageMedia(MediaRef m) async {
    setState(() {
      _stagedMedia = _stagedMedia.where((s) => s.id != m.id).toList();
    });
    // Clean up the bytes we wrote when the user picked this media. The
    // bytes were persisted by PickAndPersistMedia; an explicit × is a
    // "throw it away" signal, not a "keep an orphan" one.
    await _deleteStagedBytes(m);
  }

  /// Clear-on-send (bug B-c): the composer empties the instant the user taps
  /// send; the message shows up as a pending bubble and every outcome
  /// (success, failure, retry) is reported through `ChatState`, never
  /// thrown back here. Edit mode saves through [EditMessage] instead.
  void _sendMessage() {
    final editing = _editing;
    if (editing != null) {
      unawaited(_saveEdit(editing));
      return;
    }

    final text = _messageController.text.trim();
    if (!isValidMessageInput(text: text, mediaCount: _stagedMedia.length)) {
      _showErrorSnackBar(
        text.length > kMessageMaxLen
            ? 'That message is too long.'
            : 'Write something or add a photo or video.',
      );
      return;
    }

    final vm = ref.read(chatScreenVmProvider);
    if (!vm.canSendMessage) {
      _showErrorSnackBar('Sign in and pick a base first.');
      return;
    }

    final mediaToSend = _stagedMedia;
    final replyToId = _replyTo?.id;
    final baseId = _draftBaseId;
    final mentionUids = mentionUidsInText(
      text: text,
      picked: _pickedCandidates(vm.selectedBase!.id),
    );
    _suppressDraftWrite = true;
    _messageController.clear();
    _mentionUids.clear();
    _suppressDraftWrite = false;
    setState(() {
      _stagedMedia = const <MediaRef>[];
      _replyTo = null;
    });
    if (baseId != null) _clearDraft(baseId);

    unawaited(
      ref.read(chatControllerProvider.notifier).send(
            vm.selectedBase!.id.value,
            vm.currentUser!.id.value,
            text,
            media: mediaToSend,
            replyToId: replyToId,
            mentionUids: mentionUids,
          ),
    );
  }

  Future<void> _saveEdit(Message editing) async {
    final vm = ref.read(chatScreenVmProvider);
    if (!vm.canSendMessage) {
      _showErrorSnackBar('Sign in and pick a base first.');
      return;
    }
    if (_isOffline(vm)) {
      _showPlainSnackBar(offlineMutationCopy);
      return;
    }

    final text = _messageController.text;
    // No-op: unchanged text — leave edit mode without writing.
    if (text.trim() == editing.content.trim()) {
      _clearComposerContext(clearText: true);
      return;
    }

    final result = await ref.read(editMessageUseCaseProvider)(
      EditMessageParams(
        baseId: editing.baseId,
        messageId: editing.id,
        text: text,
        hasMedia: editing.media.isNotEmpty,
      ),
    );
    if (!mounted) return;
    result.match(
      (failure) {
        if (failure is ValidationFailure) {
          _showErrorSnackBar(failure.message);
        } else {
          _showPlainSnackBar(messageMutationFailureCopy(failure));
        }
      },
      (_) => _clearComposerContext(clearText: true),
    );
  }

  Future<void> _confirmDelete(Message message) async {
    final vm = ref.read(chatScreenVmProvider);
    if (_isOffline(vm)) {
      _showPlainSnackBar(offlineMutationCopy);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete message'),
        content: const Text('Delete this message for everyone?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final result = await ref.read(deleteMessageUseCaseProvider)(
      DeleteMessageParams(baseId: message.baseId, messageId: message.id),
    );
    if (!mounted) return;
    result.match(
      (failure) => _showPlainSnackBar(messageMutationFailureCopy(failure)),
      (_) {
        if (_editing?.id == message.id || _replyTo?.id == message.id) {
          _clearComposerContext(clearText: _editing?.id == message.id);
        }
      },
    );
  }

  void _showErrorSnackBar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  void _showPlainSnackBar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<void> _openToybox() async {
    // Starting a game clears an in-progress reply (and abandons edit).
    if (_replyTo != null || _editing != null) {
      _clearComposerContext(clearText: _editing != null);
    }
    final request = await ToyboxSheet.show(context);
    if (request == null || !mounted) return;
    await _playGame(request);
  }

  /// One Toybox tap. Retry passes [requestId] and [isOffline] back in, so a
  /// retry keeps the same id **and** the same online/offline decision.
  Future<void> _playGame(
    GameRequest request, {
    MessageId? requestId,
    bool? isOffline,
  }) async {
    final vm = ref.read(chatScreenVmProvider);
    if (!vm.canSendMessage) {
      _showErrorSnackBar('Sign in and pick a base first.');
      return;
    }
    final chat = ref.read(chatControllerProvider.notifier);
    final stage = ref.read(gameStageControllerProvider.notifier);
    final id = requestId ?? chat.newGameRequestId();
    final offline = isOffline ?? vm.freshness == ChatFreshness.cached;

    if (!offline) stage.startRolling(id, request);
    final result = await chat.playGame(
      baseId: vm.selectedBase!.id.value,
      userId: vm.currentUser!.id.value,
      request: request,
      requestId: id,
      isOffline: offline,
    );
    if (!mounted) return;

    result.match(
      (failure) {
        stage.cancelRolling(id);
        showFailureSnackBar(
          context,
          failure,
          prefix: "Game didn't start",
          onRetry: failure is ValidationFailure
              ? null
              : () => _playGame(request, requestId: id, isOffline: offline),
        );
      },
      (played) {
        final local = played.localMessage;
        if (local != null) stage.revealNow(local);
      },
    );
  }

  /// Feeds the stage. Deferred to a microtask: this runs from a listener
  /// that can fire during build, and the stage must not change state then.
  void _syncStage(List<Message> messages) {
    scheduleMicrotask(() {
      if (!mounted) return;
      final vm = ref.read(chatScreenVmProvider);
      final base = vm.selectedBase;
      if (base == null) return;
      if (!ref.read(chatControllerProvider).feed.hasValue) return;
      ref.read(gameStageControllerProvider.notifier).syncFeed(
            baseId: base.id.value,
            currentUserId: vm.currentUser?.id.value,
            messages: messages,
          );
    });
  }

  /// Failure alert for a pending send. Presenter copy (no `Exception:`
  /// prefix) with a Retry action; the bubble itself stays tappable for
  /// the same retry.
  void _showSendFailure(SendFailureEvent event) {
    if (!mounted) return;
    showFailureSnackBar(
      context,
      event.failure,
      prefix: 'Message not sent',
      onRetry: () => ref
          .read(chatControllerProvider.notifier)
          .retry(event.messageId.value),
    );
  }

  /// Call failures are listened to here, not on the call screen, so a
  /// pushed call route does not show the same failure twice.
  void _showCallFailure(CallFailureEvent event) {
    if (!mounted) return;
    final openSettings = event.failure is MicrophonePermissionFailure ||
        event.failure is CameraPermissionFailure;
    showFailureSnackBar(
      context,
      event.failure,
      onRetry: openSettings
          ? () {
              unawaited(openAppPermissionSettings());
            }
          : null,
      actionLabel: openSettings ? 'Open settings' : 'Retry',
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = ref.watch(chatScreenVmProvider);

    final currentUserId = vm.currentUser?.id.value;

    void loadBase(String baseId) {
      ref
          .read(chatControllerProvider.notifier)
          .load(baseId, userId: currentUserId);
      ref.read(reactionControllerProvider.notifier).load(baseId);
    }

    // ref.listen must be called from build; handles base changes
    ref.listen<Base?>(effectiveSelectedBaseProvider, (previous, next) {
      if (previous != null &&
          _editing == null &&
          _draftBaseId == previous.id.value) {
        _writeDraft(previous.id.value);
      }
      if (_editing != null) {
        _editing = null;
        _replyTo = null;
      }
      if (next == null) {
        _loadedBaseId = null;
        _draftBaseId = null;
        ref.read(chatControllerProvider.notifier).stop();
        ref.read(reactionControllerProvider.notifier).stop();
        return;
      }
      if (previous?.id != next.id) _draftBaseId = null;
      _loadedBaseId = next.id.value;
      loadBase(next.id.value);
    });

    ref.listen<SendFailureEvent?>(
      chatControllerProvider.select((s) => s.lastSendFailure),
      (previous, next) {
        if (next != null && next != previous) _showSendFailure(next);
      },
    );

    ref.listen<ReactionFailureEvent?>(
      reactionControllerProvider.select((s) => s.lastFailure),
      (previous, next) {
        if (next != null && next != previous) {
          showFailureSnackBar(
            context,
            next.failure,
            prefix: 'Couldn\'t update reaction',
          );
        }
      },
    );

    // Riverpod 2.6 WidgetRef.listen has no fireImmediately; seed once here.
    // _syncStage defers via scheduleMicrotask so this is safe during build.
    ref.listen<List<Message>>(
      chatScreenVmProvider.select((vm) => vm.messages),
      (previous, next) {
        _syncStage(next);
        _resolveDraftReply(next);
      },
    );
    _syncStage(vm.messages);
    _resolveDraftReply(vm.messages);

    // Initial load when opening chat with a base already selected (only once per base)
    if (vm.hasSelectedBase) {
      final baseId = vm.selectedBase!.id.value;
      _scheduleDraftLoad(baseId);
      if (_loadedBaseId != baseId) {
        _loadedBaseId = baseId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _loadedBaseId == baseId) loadBase(baseId);
        });
      }
    } else {
      _loadedBaseId = null;
      _draftBaseId = null;
    }

    // One-shot on screen entry only — do NOT invalidate every rebuild
    // (that caused an infinite basesList refetch / log-flood loop).
    if (!_didRefreshBasesOnEntry) {
      _didRefreshBasesOnEntry = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(basesListProvider);
      });
    }

    if (!vm.hasSelectedBase) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Chat'),
          backgroundColor: Theme.of(context).colorScheme.surface,
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 64,
                color: Colors.grey,
              ),
              SizedBox(height: 16),
              Text(
                'Please select a base to start chatting',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final chatState = ref.watch(chatControllerProvider);
    final gameOnStage = ref.watch(
      gameStageControllerProvider.select((s) => s.current != null),
    );
    final baseId = vm.selectedBase!.id.value;
    final callScope = CallScope.base(vm.selectedBase!.id);
    ref.listen<CallFailureEvent?>(
      callControllerProvider(callScope).select((state) => state.lastFailure),
      (previous, next) {
        if (next != null && next != previous) _showCallFailure(next);
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Chat - ${vm.selectedBase!.name}'),
        backgroundColor: Theme.of(context).colorScheme.surface,
        actions: [
          CallStartButton(scope: callScope),
        ],
      ),
      body: Column(
        children: [
          CallBanner(scope: callScope),
          CachedMessagesBanner(
            freshness: vm.freshness,
            hasMessages: vm.hasMessages,
          ),
          Expanded(
            child: Stack(
              children: [
                _ChatBody(
                  feedAsync: chatState.feed,
                  messages: vm.messages,
                  reactionsByMessage: vm.reactionsByMessage,
                  baseId: baseId,
                  currentUser: vm.currentUser,
                  isOwner: vm.currentUser != null &&
                      vm.selectedBase!.ownerUserId == vm.currentUser!.id,
                  onReply: _beginReply,
                  onEdit: _beginEdit,
                  onDelete: _confirmDelete,
                ),
                Positioned.fill(
                  child: GameStageOverlay(
                    onPlayAgain: (request) => _playGame(request),
                  ),
                ),
              ],
            ),
          ),
          MessageComposer(
            messageController: _messageController,
            dismissKeyboardOnTapOutside: !gameOnStage,
            onSendMessage: _sendMessage,
            canSend: vm.canSendMessage,
            baseId: vm.selectedBase!.id,
            stagedMedia: _stagedMedia,
            onStage: _stageMedia,
            onStageMany: _stagePicked,
            onUnstage: _unstageMedia,
            onOpenToybox: _openToybox,
            isEditing: _editing != null,
            editingHasMedia: _editing?.media.isNotEmpty ?? false,
            contextLabel: _editing != null
                ? 'Editing message'
                : _replyTo != null
                    ? 'Replying to ${ref.watch(memberPresentationProvider(_replyTo!.userId.value)).nickname}'
                    : null,
            onClearContext: (_editing != null || _replyTo != null)
                ? () => _clearComposerContext(clearText: _editing != null)
                : null,
            mentionCandidates: _editing == null
                ? _mentionCandidates(
                    vm.selectedBase!.id,
                    vm.currentUser?.id.value,
                  )
                : const [],
            onMentionInserted: _recordMention,
            isSending: chatState.pending.any(
              (p) =>
                  p.message.baseId == vm.selectedBase!.id &&
                  (p.message.syncStatus == SyncStatus.uploading ||
                      p.message.syncStatus == SyncStatus.localOnly) &&
                  p.message.media.any((m) => m.type == MediaType.video),
            ),
          ),
        ],
      ),
    );
  }
}

/// Single place for chat content: loading / error+retry / empty / message list.
/// Uses AsyncValue.when at screen level. [messages] is the VM's merged
/// (feed ∪ pending, deduped) list — rendered instead of the raw feed so
/// pending bubbles appear inline.
class _ChatBody extends ConsumerWidget {
  const _ChatBody({
    required this.feedAsync,
    required this.messages,
    required this.reactionsByMessage,
    required this.baseId,
    required this.currentUser,
    required this.isOwner,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
  });

  final AsyncValue<ChatFeed> feedAsync;
  final List<Message> messages;
  final Map<String, ReactionGroup> reactionsByMessage;
  final String baseId;
  final User? currentUser;
  final bool isOwner;
  final ValueChanged<Message> onReply;
  final ValueChanged<Message> onEdit;
  final ValueChanged<Message> onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return feedAsync.when(
      loading: () => const _ChatStateContent(
        kind: _ChatStateKind.loading,
      ),
      error: (Object error, StackTrace stackTrace) => _ChatStateContent(
        kind: _ChatStateKind.error,
        error: error,
        stackTrace: stackTrace,
        onRetry: () => ref.read(chatControllerProvider.notifier).load(
              baseId,
              userId: currentUser?.id.value,
            ),
      ),
      data: (ChatFeed feed) {
        if (messages.isEmpty) {
          return const _ChatStateContent(kind: _ChatStateKind.empty);
        }
        return _ChatMessageList(
          messages: messages,
          reactionsByMessage: reactionsByMessage,
          baseId: baseId,
          currentUserId: currentUser?.id.value,
          isOwner: isOwner,
          onReply: onReply,
          onEdit: onEdit,
          onDelete: onDelete,
        );
      },
    );
  }
}

enum _ChatStateKind { loading, error, empty }

class _ChatStateContent extends StatelessWidget {
  const _ChatStateContent({
    required this.kind,
    this.error,
    this.stackTrace,
    this.onRetry,
  });

  final _ChatStateKind kind;
  final Object? error;
  final StackTrace? stackTrace;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    switch (kind) {
      case _ChatStateKind.loading:
        return const Center(child: CircularProgressIndicator());
      case _ChatStateKind.error:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  "Couldn't load messages.",
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  DebugErrorDetails(
                    error: error,
                    stackTrace: stackTrace,
                    child: Text(
                      userMessage(error),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
                if (onRetry != null) ...[
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: onRetry,
                    child: const Text('Retry'),
                  ),
                ],
              ],
            ),
          ),
        );
      case _ChatStateKind.empty:
        return const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 64,
                color: Colors.grey,
              ),
              SizedBox(height: 16),
              Text(
                'No messages yet. Start the conversation!',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        );
    }
  }
}

/// Message list with scroll-to-latest when new messages appear.
class _ChatMessageList extends ConsumerStatefulWidget {
  const _ChatMessageList({
    required this.messages,
    required this.reactionsByMessage,
    required this.baseId,
    required this.currentUserId,
    required this.isOwner,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
  });

  final List<Message> messages;
  final Map<String, ReactionGroup> reactionsByMessage;
  final String baseId;
  final String? currentUserId;
  final bool isOwner;
  final ValueChanged<Message> onReply;
  final ValueChanged<Message> onEdit;
  final ValueChanged<Message> onDelete;

  @override
  ConsumerState<_ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends ConsumerState<_ChatMessageList> {
  final ScrollController _scrollController = ScrollController();
  int _previousMessageCount = 0;

  /// Memoized id → message for reply-quote lookup. Rebuilt when the list
  /// identity changes (VM merge returns a new list each emission).
  List<Message>? _messagesForIndex;
  Map<MessageId, Message>? _messagesById;

  MentionCandidate? _memberNamed(List<BaseMember> members, String uid) {
    for (final member in members) {
      if (member.userId.value != uid) continue;
      final profile = ref.watch(profileProvider(member.userId)).asData?.value;
      return MentionCandidate(
        uid: uid,
        nickname: mentionDisplayName(
          profileNickname: profile?.nickname,
          memberNickname: member.nickname,
        ),
      );
    }
    return null;
  }

  Map<MessageId, Message> get _byId {
    if (!identical(_messagesForIndex, widget.messages) ||
        _messagesById == null) {
      _messagesForIndex = widget.messages;
      _messagesById = {
        for (final m in widget.messages) m.id: m,
      };
    }
    return _messagesById!;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Scroll to bottom when new message appears (reverse: true => 0 is bottom)
    if (widget.messages.length > _previousMessageCount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
      _previousMessageCount = widget.messages.length;
    } else if (widget.messages.length < _previousMessageCount) {
      _previousMessageCount = widget.messages.length;
    }

    final byId = _byId;
    final pending = ref.watch(
      chatControllerProvider.select((s) => s.pending),
    );
    final gallery = chatGallery(widget.messages);
    final hasLocation = widget.messages.any((m) => m.location != null);
    final hasMentions = widget.messages.any((m) => m.mentionUids.isNotEmpty);
    final members = hasMentions
        ? ref.watch(locationMembersProvider(widget.baseId.bid)).valueOrNull
        : null;
    final places =
        hasLocation ? ref.watch(placeIndexProvider).valueOrNull : null;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView.builder(
        controller: _scrollController,
        reverse: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: widget.messages.length,
        itemBuilder: (context, index) {
          final message = widget.messages[index];
          final member =
              ref.watch(memberPresentationProvider(message.userId.value));
          final isFailed = message.syncStatus == SyncStatus.failed;
          PendingSend? pendingEntry;
          for (final entry in pending) {
            if (entry.id == message.id.value) {
              pendingEntry = entry;
              break;
            }
          }
          final cancelled =
              pendingEntry?.failure is UploadCancelledFailure;
          final me = widget.currentUserId;
          final isMine = me != null && me == message.userId.value;
          final canEdit = isMine &&
              message.game == null &&
              message.location == null &&
              !message.isPending;
          final canDelete = !message.isPending &&
              ((isMine && message.game == null) || widget.isOwner);
          final loc = message.location;
          final place = loc == null || places == null
              ? null
              : places.nearest(loc.lat, loc.lng);
          final replyId = message.replyToId;
          final repliedTo = replyId == null ? null : byId[replyId];
          final repliedToAuthor = repliedTo == null
              ? null
              : ref
                  .watch(
                    memberPresentationProvider(repliedTo.userId.value),
                  )
                  .nickname;
          return MessageBubble(
            key: ValueKey(message.id.value),
            message: message,
            currentUserId: me,
            senderNickname: member.nickname,
            senderColor: member.nameColor,
            reactions: widget.reactionsByMessage[message.id.value],
            replyTo: repliedTo,
            replyToAuthorName: repliedToAuthor,
            canEdit: canEdit,
            canDelete: canDelete,
            onReply: me == null || message.isPending
                ? null
                : () => widget.onReply(message),
            onEdit: canEdit ? () => widget.onEdit(message) : null,
            onDelete: canDelete ? () => widget.onDelete(message) : null,
            gallery: gallery,
            locationPlace: place,
            mentions: members == null
                ? const []
                : [
                    for (final uid in message.mentionUids)
                      if (_memberNamed(members, uid) case final named?) named,
                  ],
            onOpenLocation: loc == null
                ? null
                : () {
                    ref.read(sharedMapPointProvider.notifier).state =
                        SharedMapPoint(
                      lat: loc.lat,
                      lng: loc.lng,
                      label: place ?? MessageBubble.locationFallbackTitle,
                    );
                    ref.read(pendingHomeTabProvider.notifier).state =
                        locationHomeTab;
                  },
            onReact: me == null || message.isPending
                ? null
                : (kind) =>
                    ref.read(reactionControllerProvider.notifier).toggle(
                          baseId: widget.baseId,
                          target: ReactionTarget(
                            kind: ReactionTargetKind.message,
                            id: message.id.value,
                          ),
                          userId: me,
                          kind: kind,
                        ),
            cancelled: cancelled,
            onCancel: () => ref
                .read(chatControllerProvider.notifier)
                .cancel(message.id.value),
            onRetry: isFailed
                ? () => ref
                    .read(chatControllerProvider.notifier)
                    .retry(message.id.value)
                : null,
            onDiscard: isFailed
                ? () => ref
                    .read(chatControllerProvider.notifier)
                    .discard(message.id.value)
                : null,
          );
        },
      ),
    );
  }
}
