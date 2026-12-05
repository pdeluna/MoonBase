import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_actions_sheet.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_bubble.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_sheet_action.dart';
import 'package:moonbase_skeleton/features/reactions/domain/entities/reaction_kind.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/widgets/reaction_picker_sheet.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

Message _msg({
  String userId = 'me',
  SyncStatus status = SyncStatus.synced,
  ChatGame? game,
}) =>
    Message(
      id: const MessageId('m1'),
      baseId: const BaseId('b1'),
      userId: UserId(userId),
      content: 'hello',
      createdAt: DateTime.utc(2026, 9, 27),
      syncStatus: status,
      game: game,
    );

Future<MessageSheetAction?> _openSheet(
  WidgetTester tester, {
  bool showReply = true,
  bool showEdit = false,
  bool showDelete = false,
}) async {
  MessageSheetAction? result;
  await tester.pumpWidget(_host(Builder(
    builder: (context) => ElevatedButton(
      onPressed: () async {
        result = await MessageActionsSheet.show(
          context,
          showReply: showReply,
          showEdit: showEdit,
          showDelete: showDelete,
        );
      },
      child: const Text('open'),
    ),
  )));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  group('MessageActionsSheet rows', () {
    testWidgets('own text: Reply, Edit, Delete', (tester) async {
      await _openSheet(tester, showReply: true, showEdit: true, showDelete: true);
      expect(find.byKey(MessageActionsSheet.replyKey), findsOneWidget);
      expect(find.byKey(MessageActionsSheet.editKey), findsOneWidget);
      expect(find.byKey(MessageActionsSheet.deleteKey), findsOneWidget);
      for (final k in ReactionKind.values) {
        expect(find.byKey(ReactionPickerSheet.optionKey(k)), findsOneWidget);
      }
    });

    testWidgets('someone else as member: Reply only', (tester) async {
      await _openSheet(tester, showReply: true, showEdit: false, showDelete: false);
      expect(find.byKey(MessageActionsSheet.replyKey), findsOneWidget);
      expect(find.byKey(MessageActionsSheet.editKey), findsNothing);
      expect(find.byKey(MessageActionsSheet.deleteKey), findsNothing);
    });

    testWidgets('someone else as owner: Reply and Delete', (tester) async {
      await _openSheet(tester, showReply: true, showEdit: false, showDelete: true);
      expect(find.byKey(MessageActionsSheet.replyKey), findsOneWidget);
      expect(find.byKey(MessageActionsSheet.editKey), findsNothing);
      expect(find.byKey(MessageActionsSheet.deleteKey), findsOneWidget);
    });

    testWidgets('own game: Reply only', (tester) async {
      await _openSheet(tester, showReply: true, showEdit: false, showDelete: false);
      expect(find.byKey(MessageActionsSheet.replyKey), findsOneWidget);
      expect(find.byKey(MessageActionsSheet.editKey), findsNothing);
      expect(find.byKey(MessageActionsSheet.deleteKey), findsNothing);
    });

    testWidgets('tapping Reply pops MessageSheetReply', (tester) async {
      MessageSheetAction? result;
      await tester.pumpWidget(_host(Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            result = await MessageActionsSheet.show(
              context,
              showReply: true,
              showEdit: true,
              showDelete: true,
            );
          },
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(MessageActionsSheet.replyKey));
      await tester.pumpAndSettle();
      expect(result, isA<MessageSheetReply>());
    });
  });

  group('MessageBubble sheet gating', () {
    testWidgets('pending: long-press does not open the sheet', (tester) async {
      await tester.pumpWidget(_host(MessageBubble(
        message: _msg(status: SyncStatus.uploading),
        currentUserId: 'me',
        onReact: (_) {},
        onReply: () {},
        canEdit: true,
        onEdit: () {},
        canDelete: true,
        onDelete: () {},
      )));
      await tester.longPress(find.text('hello'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(MessageActionsSheet), findsNothing);
    });

    testWidgets('failed: long-press does not open the sheet', (tester) async {
      await tester.pumpWidget(_host(MessageBubble(
        message: _msg(status: SyncStatus.failed),
        currentUserId: 'me',
        onRetry: () {},
        onDiscard: () {},
        onReact: (_) {},
        onReply: () {},
      )));
      await tester.longPress(find.text('hello'));
      await tester.pumpAndSettle();
      expect(find.byType(MessageActionsSheet), findsNothing);
    });
  });
}
