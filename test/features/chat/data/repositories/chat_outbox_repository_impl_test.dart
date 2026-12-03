import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_outbox_shared_prefs_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_outbox_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';

void main() {
  test('upsert/loadAll keeps a local DiceRollGame across SharedPrefs JSON',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final outbox = ChatOutboxRepositoryImpl(
      local: ChatOutboxSharedPrefsDataSource(prefs),
    );

    final game = DiceRollGame(
      source: GameSource.local,
      sides: 6,
      rolls: const [3, 5],
      playedAt: DateTime.utc(2026, 3, 15, 12),
      prompt: 'Dishes?',
    );
    final message = Message(
      id: const MessageId('game-1'),
      baseId: const BaseId('b1'),
      userId: const UserId('u1'),
      content: 'Dishes? — 🎲 Rolled 2d6: 3 + 5 = 8 (offline)',
      createdAt: DateTime.utc(2026, 3, 15, 12),
      syncStatus: SyncStatus.failed,
      game: game,
    );

    final upserted = await outbox.upsert(message);
    expect(upserted.isRight, isTrue);

    final loaded = await outbox.loadAll();
    expect(loaded.isRight, isTrue);
    final rows = loaded.getOrElse(() => throw StateError('expected Right'));
    expect(rows, hasLength(1));
    expect(rows.single.game, game);
  });
}
