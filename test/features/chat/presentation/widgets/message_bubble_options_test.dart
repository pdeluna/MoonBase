import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_bubble.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

Message _msg({
  String id = 'm1',
  String content = 'hello',
  MessageId? replyToId,
  DateTime? editedAt,
  List<MediaRef> media = const [],
}) =>
    Message(
      id: MessageId(id),
      baseId: const BaseId('b1'),
      userId: const UserId('u1'),
      content: content,
      createdAt: DateTime.utc(2026, 9, 27),
      replyToId: replyToId,
      editedAt: editedAt,
      media: media,
    );

void main() {
  group('edited label', () {
    testWidgets('shows when editedAt is set', (tester) async {
      await tester.pumpWidget(_host(MessageBubble(
        message: _msg(editedAt: DateTime.utc(2026, 9, 28)),
        currentUserId: 'u1',
      )));
      expect(find.byKey(MessageBubble.editedKey('m1')), findsOneWidget);
      expect(find.text('edited'), findsOneWidget);
    });

    testWidgets('absent when editedAt is null', (tester) async {
      await tester.pumpWidget(_host(MessageBubble(
        message: _msg(),
        currentUserId: 'u1',
      )));
      expect(find.byKey(MessageBubble.editedKey('m1')), findsNothing);
      expect(find.text('edited'), findsNothing);
    });
  });

  group('reply quote', () {
    testWidgets('shows author and first line', (tester) async {
      final original = _msg(id: 'orig', content: 'line one\nline two');
      await tester.pumpWidget(_host(MessageBubble(
        message: _msg(replyToId: const MessageId('orig'), content: 're'),
        currentUserId: 'u1',
        replyTo: original,
        replyToAuthorName: 'Alice',
      )));
      expect(find.byKey(MessageBubble.replyQuoteKey('m1')), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('line one'), findsOneWidget);
    });

    testWidgets('photo label when original has no text', (tester) async {
      final original = _msg(
        id: 'orig',
        content: '',
        media: const [
          MediaRef(
            id: MediaId('p'),
            type: MediaType.image,
            storageKey: 'b1/p.jpg',
          ),
        ],
      );
      await tester.pumpWidget(_host(MessageBubble(
        message: _msg(replyToId: const MessageId('orig'), content: 're'),
        currentUserId: 'u1',
        replyTo: original,
        replyToAuthorName: 'Bob',
      )));
      expect(find.text('Photo'), findsOneWidget);
    });

    testWidgets('missing original → deleted copy, no author', (tester) async {
      await tester.pumpWidget(_host(MessageBubble(
        message: _msg(replyToId: const MessageId('gone'), content: 're'),
        currentUserId: 'u1',
        senderNickname: 'Replier',
        replyTo: null,
      )));
      final quote = find.byKey(MessageBubble.replyQuoteKey('m1'));
      expect(
        find.descendant(
          of: quote,
          matching: find.text('Original message was deleted'),
        ),
        findsOneWidget,
      );
      // Quote has no author line (bubble sender nickname is separate).
      expect(
        find.descendant(of: quote, matching: find.text('Unknown')),
        findsNothing,
      );
      expect(
        find.descendant(of: quote, matching: find.text('Replier')),
        findsNothing,
      );
    });
  });
}
