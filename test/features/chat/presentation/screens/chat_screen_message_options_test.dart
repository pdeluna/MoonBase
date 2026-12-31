import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../calls/presentation/idle_call_overrides.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';
import 'package:moonbase_skeleton/features/profile/domain/entities/profile.dart';
import 'package:moonbase_skeleton/features/profile/presentation/providers/profile_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_outbox_local_data_source_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_outbox_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_feed.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_freshness.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/stream_messages.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/chat_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/screens/chat_screen.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_actions_sheet.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_bubble.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/message_composer.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';
import 'package:moonbase_skeleton/features/reactions/data/datasources/reaction_data_source_impl.dart';
import 'package:moonbase_skeleton/features/reactions/data/repositories/reaction_repository_impl.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/providers/reaction_providers.dart';

class _OptionsRepo implements ChatRepository {
  _OptionsRepo({
    required this.messages,
    this.freshness = ChatFreshness.live,
  });

  List<Message> messages;
  ChatFreshness freshness;
  final List<String> editCalls = <String>[];
  final List<String> deleteCalls = <String>[];
  final List<MessageId?> sendReplyIds = <MessageId?>[];
  final List<List<String>> sentMentions = <List<String>>[];

  final _feed = StreamController<ChatFeed>.broadcast();

  void emit() {
    _feed.add(ChatFeed(messages: List.of(messages), freshness: freshness));
  }

  @override
  Stream<ChatFeed> streamMessages(BaseId baseId) async* {
    yield ChatFeed(messages: List.of(messages), freshness: freshness);
    yield* _feed.stream;
  }

  @override
  Future<Either<Failure, Message>> sendMessage({
    required BaseId baseId,
    required UserId userId,
    required String content,
    List<MediaRef> media = const [],
    MessageId? messageId,
    ChatGame? game,
    MessageId? replyToId,
    ChatLocation? location,
    List<String>? mentionUids,
  }) async {
    sendReplyIds.add(replyToId);
    sentMentions.add(mentionUids ?? const []);
    final m = Message(
      id: messageId ?? MessageId('sent-${sendReplyIds.length}'),
      baseId: baseId,
      userId: userId,
      content: content,
      createdAt: DateTime.utc(2026, 9, 28),
      media: media,
      replyToId: replyToId,
      mentionUids: mentionUids ?? const [],
    );
    messages = [...messages, m];
    emit();
    return Right(m);
  }

  @override
  Future<Either<Failure, void>> editMessage({
    required BaseId baseId,
    required MessageId messageId,
    required String text,
  }) async {
    editCalls.add('${messageId.value}:$text');
    messages = [
      for (final m in messages)
        if (m.id == messageId)
          m.copyWith(content: text, editedAt: DateTime.utc(2026, 9, 29))
        else
          m,
    ];
    emit();
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> deleteMessage({
    required BaseId baseId,
    required MessageId messageId,
  }) async {
    deleteCalls.add(messageId.value);
    messages = messages.where((m) => m.id != messageId).toList();
    emit();
    return const Right(null);
  }

  @override
  Future<Either<Failure, List<Message>>> listMessages({
    required BaseId baseId,
    DateTime? before,
    int limit = 50,
  }) async =>
      Right(messages);
}

class _UnusedMediaStorage implements MediaStorage {
  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw StateError('unused');

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
    MediaUploadControl? control,
  }) =>
      throw StateError('unused');

  @override
  Future<String> resolveUri(String key) async =>
      throw const NetworkFailure('unused');

  @override
  String? posterKeyFor(String videoKey) => null;

  @override
  Future<void> delete(String key) async {}
}

class _ChatHarness extends StatefulWidget {
  const _ChatHarness();

  @override
  State<_ChatHarness> createState() => _ChatHarnessState();
}

class _ChatHarnessState extends State<_ChatHarness> {
  bool showChat = true;

  void setVisible(bool show) => setState(() => showChat = show);

  @override
  Widget build(BuildContext context) =>
      showChat ? const ChatScreen() : const SizedBox.shrink();
}

void _setChatVisible(WidgetTester tester, bool show) {
  tester.state<_ChatHarnessState>(find.byType(_ChatHarness)).setVisible(show);
}

Future<void> _pumpChat(
  WidgetTester tester, {
  required _OptionsRepo repo,
  required User me,
  required Base base,
  StateProvider<Base>? selectedBase,
  List<BaseMember> members = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...idleCallProviderOverrides(),
        effectiveSelectedBaseProvider.overrideWith(
          (ref) => selectedBase == null ? base : ref.watch(selectedBase),
        ),
        currentUserProvider.overrideWith((ref) => AsyncValue<User?>.data(me)),
        basesListProvider.overrideWith((ref) async => [base]),
        memberPresentationProvider.overrideWith(
          (ref, id) => MemberPresentation(
            nickname: id == me.id.value ? me.nickname : 'other',
            nameColor: Colors.blue,
          ),
        ),
        reactionRepositoryProvider.overrideWithValue(
          ReactionRepositoryImpl(source: InMemoryReactionDataSource()),
        ),
        locationMembersProvider.overrideWith((ref, id) async => members),
        profileProvider.overrideWith((ref, id) async {
          for (final member in members) {
            if (member.userId == id && member.nickname.isNotEmpty) {
              return Profile(
                userId: id,
                nickname: member.nickname,
                updatedAt: DateTime.utc(2026, 12, 20),
              );
            }
          }
          return null;
        }),
        chatRepositoryProvider.overrideWithValue(repo),
        mediaStorageProvider.overrideWithValue(_UnusedMediaStorage()),
        cloudMediaStorageProvider.overrideWithValue(_UnusedMediaStorage()),
        chatControllerProvider.overrideWith((ref) => ChatController(
              SendMessage(
                repo,
                stagingStorage: _UnusedMediaStorage(),
                cloudStorage: _UnusedMediaStorage(),
              ),
              StreamMessages(repo),
              outbox: ChatOutboxRepositoryImpl(
                local: InMemoryChatOutboxDataSource(),
              ),
            )),
      ],
      child: const MaterialApp(home: _ChatHarness()),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  final baseOwnedByMe = Base(
    id: const BaseId('b1'),
    name: 'Base 1',
    ownerUserId: const UserId('me'),
    createdAt: DateTime(2026),
  );
  final baseOwnedByOther = Base(
    id: const BaseId('b1'),
    name: 'Base 1',
    ownerUserId: const UserId('owner'),
    createdAt: DateTime(2026),
  );
  const me = User(id: UserId('me'), nickname: 'kiddo');

  Message ownText() => Message(
        id: const MessageId('own'),
        baseId: const BaseId('b1'),
        userId: const UserId('me'),
        content: 'mine',
        createdAt: DateTime.utc(2026, 9, 27),
      );

  Message otherText() => Message(
        id: const MessageId('other'),
        baseId: const BaseId('b1'),
        userId: const UserId('u2'),
        content: 'theirs',
        createdAt: DateTime.utc(2026, 9, 26),
      );

  Message ownPhoto({String content = 'caption'}) => Message(
        id: const MessageId('own-photo'),
        baseId: const BaseId('b1'),
        userId: const UserId('me'),
        content: content,
        createdAt: DateTime.utc(2026, 9, 27),
        media: const [
          MediaRef(
            id: MediaId('p1'),
            type: MediaType.image,
            storageKey: 'b1/p1.jpg',
          ),
        ],
      );

  testWidgets('message list dismisses the keyboard on drag', (tester) async {
    final repo = _OptionsRepo(messages: [otherText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByOther);

    expect(
      tester.widget<ListView>(find.byType(ListView)).keyboardDismissBehavior,
      ScrollViewKeyboardDismissBehavior.onDrag,
    );
  });

  testWidgets('context bar: reply sends with replyToId', (tester) async {
    final repo = _OptionsRepo(messages: [otherText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByOther);

    await tester.longPress(find.text('theirs'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.replyKey));
    await tester.pumpAndSettle();

    expect(find.byKey(MessageComposer.contextBarKey), findsOneWidget);
    expect(find.textContaining('Replying to'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'my reply');
    await tester.pump();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(repo.sendReplyIds, [const MessageId('other')]);
    expect(find.byKey(MessageComposer.contextBarKey), findsNothing);
  });

  testWidgets('context bar: ✕ cancels reply', (tester) async {
    final repo = _OptionsRepo(messages: [otherText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByOther);

    await tester.longPress(find.text('theirs'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.replyKey));
    await tester.pumpAndSettle();
    expect(find.byKey(MessageComposer.contextBarKey), findsOneWidget);

    await tester.tap(find.byKey(MessageComposer.contextClearKey));
    await tester.pumpAndSettle();
    expect(find.byKey(MessageComposer.contextBarKey), findsNothing);
    expect(repo.sendReplyIds, isEmpty);
  });

  testWidgets(
      'edit fills text, saves through EditMessage; attach/Toybox disabled',
      (tester) async {
    final repo = _OptionsRepo(messages: [ownText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.editKey));
    await tester.pumpAndSettle();

    expect(find.text('Editing message'), findsOneWidget);
    expect(find.text('mine'), findsWidgets);

    final attach = tester.widget<IconButton>(find.ancestor(
      of: find.byIcon(Icons.add_photo_alternate_outlined),
      matching: find.byType(IconButton),
    ));
    final toybox = tester.widget<IconButton>(find.ancestor(
      of: find.byIcon(Icons.casino_outlined),
      matching: find.byType(IconButton),
    ));
    expect(attach.onPressed, isNull);
    expect(toybox.onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'mine edited');
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(repo.editCalls, ['own:mine edited']);
    expect(find.byKey(MessageComposer.contextBarKey), findsNothing);
  });

  testWidgets('no-op edit: unchanged text skips EditMessage', (tester) async {
    final repo = _OptionsRepo(messages: [ownText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.editKey));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(repo.editCalls, isEmpty);
    expect(find.byKey(MessageComposer.contextBarKey), findsNothing);
    expect(find.text('edited'), findsNothing);
  });

  testWidgets('edit photo: empty caption saves via EditMessage',
      (tester) async {
    final repo = _OptionsRepo(messages: [ownPhoto()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);
    await tester.pump(); // MediaTile resolveUri → broken tile

    await tester.longPress(find.text('caption'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.editKey));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(
      tester
          .widget<FloatingActionButton>(
            find.widgetWithIcon(FloatingActionButton, Icons.check),
          )
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(repo.editCalls, ['own-photo:']);
    expect(find.byKey(MessageComposer.contextBarKey), findsNothing);
  });

  testWidgets('delete confirm runs DeleteMessage; cancel does nothing',
      (tester) async {
    final repo = _OptionsRepo(messages: [ownText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.deleteKey));
    await tester.pumpAndSettle();
    expect(find.text('Delete this message for everyone?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.deleteCalls, isEmpty);

    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.deleteKey));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(repo.deleteCalls, ['own']);
  });

  testWidgets('offline: edit and delete show snackbar and call nothing',
      (tester) async {
    final repo = _OptionsRepo(
      messages: [ownText()],
      freshness: ChatFreshness.cached,
    );
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.editKey));
    await tester.pumpAndSettle();
    expect(
      find.text("You're offline. Try again when you're connected."),
      findsOneWidget,
    );
    expect(find.text('Editing message'), findsNothing);
    expect(repo.editCalls, isEmpty);

    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.deleteKey));
    await tester.pumpAndSettle();
    expect(
      find.text("You're offline. Try again when you're connected."),
      findsWidgets,
    );
    expect(find.text('Delete this message for everyone?'), findsNothing);
    expect(repo.deleteCalls, isEmpty);
  });

  TextEditingController composer(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  testWidgets('typing keeps the cursor at the insertion point', (tester) async {
    final repo = _OptionsRepo(messages: const []);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    composer(tester).selection = const TextSelection.collapsed(offset: 2);

    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'HeXllo',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    await tester.pump();

    expect(composer(tester).text, 'HeXllo');
    expect(
        composer(tester).selection, const TextSelection.collapsed(offset: 3));
  });

  testWidgets('leaving the tab restores this base draft', (tester) async {
    final repo = _OptionsRepo(messages: [otherText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.longPress(find.text('theirs'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.replyKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'keep me');
    await tester.pump();

    _setChatVisible(tester, false);
    await tester.pump();
    _setChatVisible(tester, true);
    await tester.pump();
    await tester.pump();

    expect(composer(tester).text, 'keep me');
    expect(find.textContaining('Replying to'), findsOneWidget);
  });

  testWidgets('each base keeps its own draft', (tester) async {
    final repo = _OptionsRepo(messages: const []);
    final other = Base(
      id: const BaseId('b2'),
      name: 'Base 2',
      ownerUserId: const UserId('me'),
      createdAt: DateTime(2026),
    );
    final selected = StateProvider<Base>((ref) => baseOwnedByMe);
    await _pumpChat(
      tester,
      repo: repo,
      me: me,
      base: baseOwnedByMe,
      selectedBase: selected,
    );

    await tester.enterText(find.byType(TextField), 'for family');
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatScreen)),
    );
    container.read(selected.notifier).state = other;
    await tester.pump();
    await tester.pump();
    expect(composer(tester).text, isEmpty);

    await tester.enterText(find.byType(TextField), 'for other');
    await tester.pump();

    container.read(selected.notifier).state = baseOwnedByMe;
    await tester.pump();
    await tester.pump();
    expect(composer(tester).text, 'for family');

    container.read(selected.notifier).state = other;
    await tester.pump();
    await tester.pump();
    expect(composer(tester).text, 'for other');
  });

  testWidgets('send clears the draft', (tester) async {
    final repo = _OptionsRepo(messages: const []);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.enterText(find.byType(TextField), 'bye');
    await tester.pump();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    _setChatVisible(tester, false);
    await tester.pump();
    _setChatVisible(tester, true);
    await tester.pump();
    await tester.pump();
    expect(composer(tester).text, isEmpty);
  });

  testWidgets('leaving during an edit keeps the previous draft',
      (tester) async {
    final repo = _OptionsRepo(messages: [ownText()]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    await tester.enterText(find.byType(TextField), 'draft text');
    await tester.pump();
    await tester.longPress(find.text('mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MessageActionsSheet.editKey));
    await tester.pumpAndSettle();
    expect(composer(tester).text, 'mine');

    _setChatVisible(tester, false);
    await tester.pump();
    _setChatVisible(tester, true);
    await tester.pump();
    await tester.pump();

    expect(find.text('Editing message'), findsNothing);
    expect(composer(tester).text, 'draft text');
  });

  testWidgets('a location message has no Edit and shows approx',
      (tester) async {
    final captured = DateTime.utc(2026, 12, 20, 15);
    final repo = _OptionsRepo(messages: [
      Message(
        id: const MessageId('own-loc'),
        baseId: const BaseId('b1'),
        userId: const UserId('me'),
        content: '📍 Near Shibuya',
        createdAt: captured,
        location: ChatLocation(
          lat: 35.6,
          lng: 139.7,
          accuracyM: 150,
          capturedAt: captured,
        ),
      ),
    ]);
    await _pumpChat(tester, repo: repo, me: me, base: baseOwnedByMe);

    expect(find.text('📍 Near Shibuya'), findsNothing);
    expect(find.text(MessageBubble.locationFallbackTitle), findsOneWidget);
    expect(find.text('approx.'), findsOneWidget);
    final local = captured.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    expect(find.text('Shared at $hh:$mm'), findsOneWidget);

    await tester.longPress(find.byKey(const Key('location-message-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(MessageActionsSheet.editKey), findsNothing);
    expect(find.byKey(MessageActionsSheet.replyKey), findsOneWidget);
    expect(find.byKey(MessageActionsSheet.deleteKey), findsOneWidget);
  });

  testWidgets('at suggests members, not you, and drops a deleted token',
      (tester) async {
    final repo = _OptionsRepo(messages: const []);
    await _pumpChat(
      tester,
      repo: repo,
      me: me,
      base: baseOwnedByMe,
      members: _roster,
    );

    await tester.enterText(find.byType(TextField), '@');
    await tester.pump();
    expect(find.byKey(const Key('mention-suggestion-bob')), findsOneWidget);
    expect(find.byKey(const Key('mention-suggestion-cara')), findsOneWidget);
    expect(find.byKey(const Key('mention-suggestion-me')), findsNothing);

    await tester.tap(find.byKey(const Key('mention-suggestion-bob')));
    await tester.pump();
    expect(composer(tester).text, '@Bob ');

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pump();
    expect(repo.sentMentions, [isEmpty]);
  });

  testWidgets('a mention is highlighted, and yours is stronger',
      (tester) async {
    final repo = _OptionsRepo(messages: [
      Message(
        id: const MessageId('m-mention'),
        baseId: const BaseId('b1'),
        userId: const UserId('bob'),
        content: '@Bob @kiddo hey',
        createdAt: DateTime.utc(2026, 12, 20),
        mentionUids: const ['bob', 'me'],
      ),
    ]);
    await _pumpChat(
      tester,
      repo: repo,
      me: me,
      base: baseOwnedByMe,
      members: _roster,
    );

    final weights = <String, FontWeight?>{};
    final rich = tester.widget<RichText>(
      find.byWidgetPredicate((widget) {
        if (widget is! RichText) return false;
        return widget.text.toPlainText().contains('@kiddo');
      }),
    );
    void visit(InlineSpan span) {
      if (span is! TextSpan) return;
      final text = span.text;
      if (text == '@Bob' || text == '@kiddo') {
        weights[text!] = span.style?.fontWeight;
      }
      span.children?.forEach(visit);
    }

    visit(rich.text);
    expect(weights['@Bob'], FontWeight.w600);
    expect(weights['@kiddo'], FontWeight.w800);
  });
}

final _roster = <BaseMember>[
  BaseMember(
    userId: const UserId('me'),
    role: 'member',
    nickname: 'kiddo',
    joinedAt: _joined,
  ),
  BaseMember(
    userId: const UserId('bob'),
    role: 'member',
    nickname: 'Bob',
    joinedAt: _joined,
  ),
  BaseMember(
    userId: const UserId('cara'),
    role: 'member',
    nickname: 'Cara Jones',
    joinedAt: _joined,
  ),
];

final DateTime _joined = DateTime.utc(2026, 1, 1);
