import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';

/// One thing the stage can show.
sealed class StageEntry {
  const StageEntry();

  /// The game's message id (request id).
  String get id;
}

/// The requester's own game, waiting for the server's result.
final class StageRolling extends StageEntry {
  const StageRolling({required this.requestId, required this.request});

  final MessageId requestId;
  final GameRequest request;

  @override
  String get id => requestId.value;
}

/// A game with a final result, ready to reveal.
final class StageReveal extends StageEntry {
  const StageReveal({required this.message, required this.isMine});

  /// Always has a non-null [Message.game].
  final Message message;

  /// True when this phone played it ("Flip again" etc. only show for these).
  final bool isMine;

  ChatGame get game => message.game!;

  @override
  String get id => message.id.value;
}

class GameStageState {
  const GameStageState({this.current, this.queue = const <StageEntry>[]});

  /// What the stage shows now; null hides the stage.
  final StageEntry? current;

  /// Waiting behind [current], oldest first.
  final List<StageEntry> queue;
}

/// Decides which games play the base-wide reveal, and in what order.
///
/// Rules:
/// - The first feed seen for a base is only recorded: nothing animates on open.
/// - A new **online** game that arrives live and is under [liveWindow] old plays.
/// - An **offline** game from someone else never plays (it arrives late); it
///   shows as a card only.
/// - The requester's [StageRolling] turns into that game's reveal when its
///   message arrives.
/// - At most [maxWaiting] entries wait behind the current one. Extra games
///   from others are skipped (they stay as cards). The requester's own
///   entries are never dropped and go to the front of the queue.
/// - If the current entry is the requester's own [StageReveal], a new own
///   entry replaces it and the queue is kept.
///
/// Played ids live in memory only. A restart doesn't replay anything,
/// because of the first-feed rule.
class GameStageController extends StateNotifier<GameStageState> {
  GameStageController({
    DateTime Function()? now,
    this.liveWindow = const Duration(minutes: 2),
    this.maxWaiting = 2,
  })  : _now = now ?? (() => DateTime.now().toUtc()),
        super(const GameStageState());

  final DateTime Function() _now;
  final Duration liveWindow;
  final int maxWaiting;

  final Set<String> _seen = <String>{};
  String? _baseId;

  /// Call on every feed update with the chat's merged message list.
  void syncFeed({
    required String baseId,
    required String? currentUserId,
    required List<Message> messages,
  }) {
    if (baseId != _baseId) {
      _baseId = baseId;
      _seen
        ..clear()
        ..addAll([
          for (final m in messages)
            if (m.game != null) m.id.value,
        ]);
      state = const GameStageState();
      return;
    }

    final fresh = [
      for (final m in messages)
        if (m.game != null && !_seen.contains(m.id.value)) m,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    for (final m in fresh) {
      _seen.add(m.id.value);

      // My own server game arrived: the rolling stage becomes its reveal.
      if (_holds(m.id.value)) {
        _swap(m.id.value, StageReveal(message: m, isMine: true));
        continue;
      }

      final game = m.game!;
      if (m.isPending) continue; // my offline game: revealNow already showed it
      if (game.isOffline) continue; // late offline game from someone: card only
      if (_now().difference(m.createdAt).abs() > liveWindow) continue;

      _enqueueOther(StageReveal(
        message: m,
        isMine: currentUserId != null && m.userId.value == currentUserId,
      ));
    }
  }

  /// The requester tapped play online: show the rolling stage now.
  void startRolling(MessageId requestId, GameRequest request) {
    if (_seen.contains(requestId.value) || _holds(requestId.value)) return;
    _putOwn(StageRolling(requestId: requestId, request: request));
  }

  /// The online attempt failed: take the rolling stage down.
  void cancelRolling(MessageId requestId) => _remove(requestId.value);

  /// The requester rolled offline: reveal the pending message at once.
  void revealNow(Message localMessage) {
    _seen.add(localMessage.id.value);
    if (_holds(localMessage.id.value)) {
      _swap(
        localMessage.id.value,
        StageReveal(message: localMessage, isMine: true),
      );
      return;
    }
    _putOwn(StageReveal(message: localMessage, isMine: true));
  }

  /// Tap-to-dismiss or auto-dismiss: show the next entry, if any.
  void dismiss() {
    final queue = state.queue;
    state = GameStageState(
      current: queue.isEmpty ? null : queue.first,
      queue: queue.isEmpty ? const <StageEntry>[] : queue.sublist(1),
    );
  }

  // ---- internals ----

  bool _holds(String id) =>
      state.current?.id == id || state.queue.any((e) => e.id == id);

  void _swap(String id, StageEntry next) {
    state = GameStageState(
      current: state.current?.id == id ? next : state.current,
      queue: [for (final e in state.queue) e.id == id ? next : e],
    );
  }

  void _remove(String id) {
    if (state.current?.id == id) {
      dismiss();
      return;
    }
    state = GameStageState(
      current: state.current,
      queue: [
        for (final e in state.queue)
          if (e.id != id) e
      ],
    );
  }

  void _putOwn(StageEntry entry) {
    if (state.current == null) {
      state = GameStageState(current: entry, queue: state.queue);
      return;
    }
    final current = state.current;
    if (current is StageReveal && current.isMine) {
      state = GameStageState(current: entry, queue: state.queue);
      return;
    }
    state = GameStageState(
      current: state.current,
      queue: [entry, ...state.queue],
    );
  }

  void _enqueueOther(StageEntry entry) {
    if (state.current == null) {
      state = GameStageState(current: entry, queue: state.queue);
      return;
    }
    if (state.queue.length >= maxWaiting) return; // spam guard: card only
    state = GameStageState(
      current: state.current,
      queue: [...state.queue, entry],
    );
  }
}

final gameStageControllerProvider =
    StateNotifierProvider<GameStageController, GameStageState>(
  (ref) => GameStageController(),
);
