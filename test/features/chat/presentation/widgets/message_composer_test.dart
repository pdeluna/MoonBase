import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_composer.dart';

void main() {
  late TextEditingController controller;

  setUp(() {
    controller = TextEditingController(text: 'hi');
  });

  tearDown(() {
    controller.dispose();
  });

  Future<void> pumpComposer(
    WidgetTester tester, {
    required bool isSending,
    bool isEditing = false,
    bool editingHasMedia = false,
    String? contextLabel,
    String? text,
  }) async {
    if (text != null) controller.text = text;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MessageComposer(
              messageController: controller,
              onSendMessage: () {},
              canSend: true,
              baseId: const BaseId('b1'),
              stagedMedia: const [],
              onStage: (_) {},
              onUnstage: (_) {},
              onOpenToybox: () {},
              isSending: isSending,
              isEditing: isEditing,
              editingHasMedia: editingHasMedia,
              contextLabel: contextLabel,
              onClearContext: contextLabel != null ? () {} : null,
            ),
          ),
        ),
      ),
    );
  }

  IconButton iconButton(WidgetTester tester, IconData icon) {
    final button = find.ancestor(
      of: find.byIcon(icon),
      matching: find.byType(IconButton),
    );
    return tester.widget<IconButton>(button);
  }

  FloatingActionButton sendFab(WidgetTester tester) =>
      tester.widget<FloatingActionButton>(find.byType(FloatingActionButton));

  testWidgets(
      'video pending (isSending) disables attach, send, and Toybox',
      (tester) async {
    await pumpComposer(tester, isSending: true);

    expect(
      iconButton(tester, Icons.add_photo_alternate_outlined).onPressed,
      isNull,
    );
    expect(iconButton(tester, Icons.casino_outlined).onPressed, isNull);
    expect(sendFab(tester).onPressed, isNull);
  });

  testWidgets(
      'photo pending leaves attach, send, and Toybox enabled (isSending false)',
      (tester) async {
    await pumpComposer(tester, isSending: false);

    expect(
      iconButton(tester, Icons.add_photo_alternate_outlined).onPressed,
      isNotNull,
    );
    expect(iconButton(tester, Icons.casino_outlined).onPressed, isNotNull);
    expect(sendFab(tester).onPressed, isNotNull);
  });

  testWidgets('editing disables attach and Toybox; shows context bar',
      (tester) async {
    await pumpComposer(
      tester,
      isSending: false,
      isEditing: true,
      contextLabel: 'Editing message',
    );

    expect(find.byKey(MessageComposer.contextBarKey), findsOneWidget);
    expect(find.text('Editing message'), findsOneWidget);
    expect(
      iconButton(tester, Icons.add_photo_alternate_outlined).onPressed,
      isNull,
    );
    expect(iconButton(tester, Icons.casino_outlined).onPressed, isNull);
  });

  testWidgets(
      'editingHasMedia: empty text enables Send; text-only edit does not',
      (tester) async {
    await pumpComposer(
      tester,
      isSending: false,
      isEditing: true,
      editingHasMedia: true,
      text: '',
      contextLabel: 'Editing message',
    );
    expect(sendFab(tester).onPressed, isNotNull);

    await pumpComposer(
      tester,
      isSending: false,
      isEditing: true,
      editingHasMedia: false,
      text: '',
      contextLabel: 'Editing message',
    );
    expect(sendFab(tester).onPressed, isNull);
  });
}
