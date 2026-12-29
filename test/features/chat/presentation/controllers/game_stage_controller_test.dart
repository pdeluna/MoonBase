import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/game_stage_controller.dart';

Message _msg({
  required String id,
  required String userId,
  required DateTime createdAt,
  required ChatGame game,
  SyncStatus syncStatus = SyncStatus.synced,
  String baseId = 'b1',
}) =>
    Message(
      id: MessageId(id),
      baseId: BaseId(baseId),
      userId: UserId(userId),
      content: 'game',
      createdAt: createdAt,
      syncStatus: syncStatus,
      game: game,
    );

ChatGame _serverCoin() => const CoinFlipGame(
      source: GameSource.server,
      face: CoinFace.heads,
    );

ChatGame _localCoin({DateTime? playedAt}) => CoinFlipGame(
      source: GameSource.local,
      face: CoinFace.tails,
      playedAt: playedAt ?? DateTime.utc(2026, 3, 15),
    );

void main() {
  late DateTime now;
  late GameStageController c;

  setUp(() {
    now = DateTime.utc(2026, 6, 1, 12);
    c = GameStageController(now: () => now);
  });

  tearDown(() => c.dispose());

  test('1. first sync records, does not play', () {
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'g1',
          userId: 'bob',
          createdAt: now.subtract(const Duration(seconds: 30)),
          game: _serverCoin(),
        ),
        _msg(
          id: 'g2',
          userId: 'alice',
          createdAt: now.subtract(const Duration(seconds: 10)),
          game: _serverCoin(),
        ),
      ],
    );

    expect(c.state.current, isNull);
    expect(c.state.queue, isEmpty);
  });

  test('2. a live online game from someone else plays', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'g-live',
          userId: 'bob',
          createdAt: now.subtract(const Duration(seconds: 10)),
          game: _serverCoin(),
        ),
      ],
    );

    final current = c.state.current;
    expect(current, isA<StageReveal>());
    expect((current as StageReveal).isMine, isFalse);
    expect(current.id, 'g-live');
  });

  test('3. an old game never plays', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'g-old',
          userId: 'bob',
          createdAt: now.subtract(const Duration(minutes: 10)),
          game: _serverCoin(),
        ),
      ],
    );

    expect(c.state.current, isNull);
    expect(c.state.queue, isEmpty);
  });

  test('4. a late offline game from someone else never plays', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'g-offline',
          userId: 'bob',
          createdAt: now.subtract(const Duration(seconds: 5)),
          game: _localCoin(),
        ),
      ],
    );

    expect(c.state.current, isNull);
    expect(c.state.queue, isEmpty);
  });

  test('5. rolling becomes the reveal', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    const requestId = MessageId('req-1');
    c.startRolling(requestId, const CoinFlipRequest());

    expect(c.state.current, isA<StageRolling>());
    expect(c.state.current!.id, 'req-1');

    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'req-1',
          userId: 'alice',
          createdAt: now,
          game: _serverCoin(),
        ),
      ],
    );

    final current = c.state.current;
    expect(current, isA<StageReveal>());
    expect((current as StageReveal).isMine, isTrue);
    expect(current.id, 'req-1');
    expect(c.state.queue, isEmpty);
  });

  test('6. spam guard caps waiting at 2', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        for (var i = 0; i < 5; i++)
          _msg(
            id: 'g$i',
            userId: 'bob',
            createdAt: now.subtract(Duration(seconds: 50 - i)),
            game: _serverCoin(),
          ),
      ],
    );

    expect(c.state.current, isA<StageReveal>());
    expect(c.state.current!.id, 'g0');
    expect(c.state.queue, hasLength(2));
    expect(c.state.queue.map((e) => e.id), ['g1', 'g2']);

    c.dismiss();
    c.dismiss();
    expect(c.state.current!.id, 'g2');
    expect(c.state.queue, isEmpty);

    c.dismiss();
    expect(c.state.current, isNull);
  });

  test('7. own entries skip the cap and go first', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        for (var i = 0; i < 3; i++)
          _msg(
            id: 'g$i',
            userId: 'bob',
            createdAt: now.subtract(Duration(seconds: 30 - i)),
            game: _serverCoin(),
          ),
      ],
    );
    expect(c.state.queue, hasLength(2));

    c.startRolling(const MessageId('mine'), const CoinFlipRequest());

    expect(c.state.queue.first, isA<StageRolling>());
    expect(c.state.queue.first.id, 'mine');
    expect(c.state.queue, hasLength(3));
  });

  test('8. revealNow and its echo', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    final pending = _msg(
      id: 'local-1',
      userId: 'alice',
      createdAt: now,
      game: _localCoin(playedAt: now),
      syncStatus: SyncStatus.uploading,
    );

    c.revealNow(pending);
    expect(c.state.current, isA<StageReveal>());
    expect(c.state.current!.id, 'local-1');

    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [pending],
    );
    expect(c.state.current!.id, 'local-1');
    expect(c.state.queue, isEmpty);

    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        pending.copyWith(syncStatus: SyncStatus.synced),
      ],
    );
    expect(c.state.current!.id, 'local-1');
    expect(c.state.queue, isEmpty);
  });

  test('9. cancelRolling empties or advances', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.startRolling(const MessageId('r1'), const CoinFlipRequest());
    c.cancelRolling(const MessageId('r1'));
    expect(c.state.current, isNull);

    c.startRolling(const MessageId('r2'), const CoinFlipRequest());
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'other',
          userId: 'bob',
          createdAt: now.subtract(const Duration(seconds: 5)),
          game: _serverCoin(),
        ),
      ],
    );
    // r2 is current (own); other enqueues behind.
    expect(c.state.current!.id, 'r2');
    expect(c.state.queue.map((e) => e.id), ['other']);

    c.cancelRolling(const MessageId('r2'));
    expect(c.state.current!.id, 'other');
    expect(c.state.queue, isEmpty);
  });

  test('10. a base switch resets', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'g-b1',
          userId: 'bob',
          createdAt: now.subtract(const Duration(seconds: 5)),
          game: _serverCoin(),
        ),
      ],
    );
    expect(c.state.current, isNotNull);

    c.syncFeed(
      baseId: 'b2',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'g-b2',
          userId: 'bob',
          baseId: 'b2',
          createdAt: now.subtract(const Duration(seconds: 5)),
          game: _serverCoin(),
        ),
      ],
    );

    expect(c.state.current, isNull);
    expect(c.state.queue, isEmpty);

    // Existing b2 games were recorded, not played on a later sync of the same set.
    c.syncFeed(
      baseId: 'b2',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'g-b2',
          userId: 'bob',
          baseId: 'b2',
          createdAt: now.subtract(const Duration(seconds: 5)),
          game: _serverCoin(),
        ),
      ],
    );
    expect(c.state.current, isNull);
  });

  test('11. startRolling replaces my open reveal and keeps the queue', () {
    c.syncFeed(baseId: 'b1', currentUserId: 'alice', messages: const []);
    c.revealNow(
      _msg(
        id: 'local-1',
        userId: 'alice',
        createdAt: now,
        game: _localCoin(playedAt: now),
        syncStatus: SyncStatus.uploading,
      ),
    );
    c.syncFeed(
      baseId: 'b1',
      currentUserId: 'alice',
      messages: [
        _msg(
          id: 'other',
          userId: 'bob',
          createdAt: now.subtract(const Duration(seconds: 5)),
          game: _serverCoin(),
        ),
      ],
    );

    expect(c.state.current!.id, 'local-1');
    expect(c.state.queue.map((e) => e.id), ['other']);

    c.startRolling(const MessageId('mine-2'), const CoinFlipRequest());

    expect(c.state.current, isA<StageRolling>());
    expect(c.state.current!.id, 'mine-2');
    expect(c.state.queue.map((e) => e.id), ['other']);
  });
}
