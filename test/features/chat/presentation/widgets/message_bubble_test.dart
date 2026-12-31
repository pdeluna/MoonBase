import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_bubble.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';
import 'package:moonbase_skeleton/features/media/presentation/widgets/media_tile.dart';

Message _msg(
  SyncStatus status, {
  String content = 'hello',
  List<MediaRef> media = const [],
}) =>
    Message(
      id: const MessageId('m1'),
      baseId: 'b1'.bid,
      userId: 'u1'.uid,
      content: content,
      createdAt: DateTime.utc(2026, 9, 27),
      syncStatus: status,
      media: media,
    );

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

/// Minimal stub so MediaTile can resolve during bubble tests with media.
class _StubMediaStorage implements MediaStorage {
  int resolveCalls = 0;

  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  }) async =>
      key;

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  }) async =>
      key;

  @override
  Future<String> resolveUri(String key) async {
    resolveCalls++;
    return 'file:///tmp/$key';
  }

  @override
  String? posterKeyFor(String videoKey) => null;
  @override
  Future<void> delete(String key) async {}
}

void main() {
  testWidgets('synced bubble shows neither spinner nor failed flag',
      (tester) async {
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(SyncStatus.synced),
      currentUserId: 'u1',
      senderNickname: 'kiddo',
    )));

    expect(find.byKey(MessageBubble.pendingKey('m1')), findsNothing);
    expect(find.byKey(MessageBubble.failedKey('m1')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('hello'), findsOneWidget);
    expect(find.text('kiddo'), findsOneWidget);
  });

  testWidgets('uploading bubble shows a spinner and "Sending…"',
      (tester) async {
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(SyncStatus.uploading),
      currentUserId: 'u1',
    )));

    expect(find.byKey(MessageBubble.pendingKey('m1')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Sending…'), findsOneWidget);
    expect(find.byKey(MessageBubble.failedKey('m1')), findsNothing);
  });

  testWidgets('uploading video bubble says "Sending video…"', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        mediaStorageProvider.overrideWithValue(_StubMediaStorage()),
      ],
      child: _host(MessageBubble(
        message: _msg(
          SyncStatus.uploading,
          media: const [
            MediaRef(
              id: MediaId('v1'),
              type: MediaType.video,
              storageKey: 'b1/v1.mp4',
            ),
          ],
        ),
        currentUserId: 'u1',
      )),
    ));

    expect(find.text('Sending video…'), findsOneWidget);
    expect(find.text('Sending…'), findsNothing);
    expect(find.byKey(MessageBubble.uploadRingKey('m1')), findsNothing);
  });

  testWidgets('sending media with a 0% entry shows the ring at once',
      (tester) async {
    final progress = UploadProgressNotifier()
      ..set(
        'm1',
        const MediaUploadProgress(
          fraction: 0,
          phase: MediaUploadPhase.uploading,
          canCancel: true,
        ),
      );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        mediaStorageProvider.overrideWithValue(_StubMediaStorage()),
        uploadProgressProvider.overrideWith((ref) => progress),
      ],
      child: _host(MessageBubble(
        message: _msg(
          SyncStatus.uploading,
          media: const [
            MediaRef(
              id: MediaId('p1'),
              type: MediaType.image,
              storageKey: 'b1/p1.jpg',
            ),
          ],
        ),
        currentUserId: 'u1',
      )),
    ));

    expect(find.byKey(MessageBubble.uploadRingKey('m1')), findsOneWidget);
    expect(find.byKey(MessageBubble.cancelUploadKey('m1')), findsOneWidget);
    expect(find.text('Sending… 0%'), findsOneWidget);
    expect(find.text('Sending…'), findsNothing);
  });

  testWidgets('cancelled media shows the cancelled label in neutral colour',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        mediaStorageProvider.overrideWithValue(_StubMediaStorage()),
      ],
      child: _host(MessageBubble(
        message: _msg(
          SyncStatus.failed,
          media: const [
            MediaRef(
              id: MediaId('p1'),
              type: MediaType.image,
              storageKey: 'b1/p1.jpg',
            ),
          ],
        ),
        currentUserId: 'u1',
        cancelled: true,
        onRetry: () {},
      )),
    ));

    expect(find.text('Cancelled · Tap to resend'), findsOneWidget);
    expect(find.text('Not sent · Tap to resend'), findsNothing);
    final label = tester.widget<Text>(find.text('Cancelled · Tap to resend'));
    final theme = Theme.of(tester.element(find.byType(MessageBubble)));
    expect(label.style?.color, theme.colorScheme.onSurfaceVariant);
  });

  testWidgets('progress labels follow phase and floor percent', (tester) async {
    final progress = UploadProgressNotifier()
      ..set(
        'm1',
        const MediaUploadProgress(
          fraction: 0.209,
          phase: MediaUploadPhase.preparing,
          canCancel: true,
        ),
      );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        mediaStorageProvider.overrideWithValue(_StubMediaStorage()),
        uploadProgressProvider.overrideWith((ref) => progress),
      ],
      child: _host(MessageBubble(
        message: _msg(
          SyncStatus.uploading,
          media: const [
            MediaRef(
              id: MediaId('v1'),
              type: MediaType.video,
              storageKey: 'b1/v1.mp4',
            ),
          ],
        ),
        currentUserId: 'u1',
      )),
    ));

    expect(find.text('Preparing video… 20%'), findsOneWidget);

    progress.set(
      'm1',
      const MediaUploadProgress(
        fraction: 0.659,
        phase: MediaUploadPhase.uploading,
        canCancel: true,
      ),
    );
    await tester.pump();
    expect(find.text('Sending video… 65%'), findsOneWidget);
  });

  testWidgets('failed media keeps the same MediaTile and resolves once',
      (tester) async {
    const media = [
      MediaRef(
        id: MediaId('p1'),
        type: MediaType.image,
        storageKey: 'b1/p1.jpg',
      ),
    ];
    final storage = _StubMediaStorage();
    final progress = UploadProgressNotifier()
      ..set(
        'm1',
        const MediaUploadProgress(
          fraction: 0,
          phase: MediaUploadPhase.uploading,
          canCancel: true,
        ),
      );
    late StateSetter setStatus;
    var status = SyncStatus.uploading;

    await tester.pumpWidget(ProviderScope(
      overrides: [
        mediaStorageProvider.overrideWithValue(storage),
        uploadProgressProvider.overrideWith((ref) => progress),
      ],
      child: _host(StatefulBuilder(
        builder: (context, setState) {
          setStatus = setState;
          return MessageBubble(
            message: _msg(status, media: media),
            currentUserId: 'u1',
          );
        },
      )),
    ));
    await tester.pump();

    final before = tester.state(find.byType(MediaTile));
    expect(storage.resolveCalls, 1);

    setStatus(() => status = SyncStatus.failed);
    await tester.pump();

    expect(identical(tester.state(find.byType(MediaTile)), before), isTrue);
    expect(storage.resolveCalls, 1);
  });

  testWidgets('text sending bubble has no upload ring', (tester) async {
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(SyncStatus.uploading),
      currentUserId: 'u1',
    )));

    expect(find.byKey(MessageBubble.uploadRingKey('m1')), findsNothing);
    expect(find.byKey(MessageBubble.cancelUploadKey('m1')), findsNothing);
    expect(find.text('Sending…'), findsOneWidget);
  });

  testWidgets(
      'failed bubble shows the flag, tap calls onRetry, dismiss '
      'calls onDiscard', (tester) async {
    var retries = 0;
    var discards = 0;
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(SyncStatus.failed),
      currentUserId: 'u1',
      onRetry: () => retries++,
      onDiscard: () => discards++,
    )));

    expect(find.byKey(MessageBubble.failedKey('m1')), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('Not sent · Tap to resend'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('hello'));
    await tester.pump();
    expect(retries, 1);
    expect(discards, 0);

    await tester.tap(find.byKey(MessageBubble.discardKey('m1')));
    await tester.pump();
    expect(discards, 1);
    expect(retries, 1);
  });

  testWidgets('failed bubble without onDiscard hides the dismiss affordance',
      (tester) async {
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(SyncStatus.failed),
      currentUserId: 'u1',
      onRetry: () {},
    )));

    expect(find.byKey(MessageBubble.discardKey('m1')), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('game bubble renders from game, never from content',
      (tester) async {
    await tester.pumpWidget(_host(MessageBubble(
      message: Message(
        id: const MessageId('g1'),
        baseId: 'b1'.bid,
        userId: 'u1'.uid,
        content: 'IGNORED',
        createdAt: DateTime.utc(2026, 9, 27),
        syncStatus: SyncStatus.synced,
        game: const DiceRollGame(
          source: GameSource.server,
          sides: 6,
          rolls: [3, 5],
        ),
      ),
      currentUserId: 'u1',
      senderNickname: 'kiddo',
    )));

    expect(find.text('8'), findsOneWidget);
    expect(find.text('IGNORED'), findsNothing);
  });

  testWidgets('an https URL is tappable and other text is unchanged',
      (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(
        SyncStatus.synced,
        content: 'see https://example.com/a please',
      ),
      currentUserId: 'u1',
      openLink: (uri) async {
        opened.add(uri);
        return true;
      },
    )));

    expect(find.textContaining('see '), findsOneWidget);
    expect(find.textContaining(' please'), findsOneWidget);
    await tester.tap(find.textContaining('https://example.com/a'));
    await tester.pump();
    expect(opened, [Uri.parse('https://example.com/a')]);
  });

  testWidgets('plain text is unchanged', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(SyncStatus.synced),
      currentUserId: 'u1',
      openLink: (uri) async {
        opened.add(uri);
        return true;
      },
    )));

    expect(find.text('hello'), findsOneWidget);
    await tester.tap(find.text('hello'));
    await tester.pump();
    expect(opened, isEmpty);
  });

  testWidgets('javascript and file strings are not links', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(_host(MessageBubble(
      message: _msg(
        SyncStatus.synced,
        content: 'javascript:alert(1) file:///tmp/a',
      ),
      currentUserId: 'u1',
      openLink: (uri) async {
        opened.add(uri);
        return true;
      },
    )));

    expect(find.text('javascript:alert(1) file:///tmp/a'), findsOneWidget);
    await tester.tap(find.text('javascript:alert(1) file:///tmp/a'));
    await tester.pump();
    expect(opened, isEmpty);
  });
}
