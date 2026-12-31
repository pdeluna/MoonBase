import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/platform_settings.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/screens/call_screen.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_outbox_local_data_source_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_outbox_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_feed.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/stream_messages.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/chat_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_screen_vm_provider.dart';
import 'package:moonbase_skeleton/features/chat/presentation/screens/chat_screen.dart';
import 'package:moonbase_skeleton/features/chat/presentation/viewmodels/chat_screen_vm.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';
import 'package:moonbase_skeleton/features/reactions/data/datasources/reaction_data_source_impl.dart';
import 'package:moonbase_skeleton/features/reactions/data/repositories/reaction_repository_impl.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/providers/reaction_providers.dart';

import '../call_widget_harness.dart';

class _EmptyChatRepo implements ChatRepository {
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
    return const Left(NetworkFailure());
  }

  @override
  Stream<ChatFeed> streamMessages(BaseId baseId) => const Stream.empty();

  @override
  Future<Either<Failure, List<Message>>> listMessages({
    required BaseId baseId,
    DateTime? before,
    int limit = 50,
  }) async =>
      const Right(<Message>[]);

  @override
  Future<Either<Failure, void>> editMessage({
    required BaseId baseId,
    required MessageId messageId,
    required String text,
  }) async =>
      const Right(null);

  @override
  Future<Either<Failure, void>> deleteMessage({
    required BaseId baseId,
    required MessageId messageId,
  }) async =>
      const Right(null);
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
  Future<String> resolveUri(String key) => throw StateError('unused');

  @override
  String? posterKeyFor(String videoKey) => null;
  @override
  Future<void> delete(String key) => throw StateError('unused');
}

void main() {
  setUpAll(registerCallWidgetFallbacks);

  late CallWidgetHarness harness;

  setUp(() {
    harness = CallWidgetHarness(baseId: 'b1');
  });

  tearDown(() async {
    resetOpenAppSettingsHandler();
    await harness.close();
  });

  testWidgets(
      'a failed join shows one settings snackbar on chat and pops the call',
      (tester) async {
    var openedSettings = 0;
    openAppSettingsHandler = () async {
      openedSettings += 1;
      return true;
    };
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => harness.join(any())).thenAnswer((_) => gate.future);
    harness.start();

    final base = Base(
      id: const BaseId('b1'),
      name: 'Base 1',
      ownerUserId: const UserId('u1'),
      createdAt: DateTime.utc(2026),
    );
    final router = GoRouter(
      initialLocation: '/chat',
      routes: [
        GoRoute(path: '/chat', builder: (_, __) => const ChatScreen()),
        GoRoute(
          path: callRoutePath,
          builder: (_, state) => CallScreen(
            baseId: state.pathParameters['baseId']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          reactionRepositoryProvider.overrideWithValue(
            ReactionRepositoryImpl(source: InMemoryReactionDataSource()),
          ),
          chatScreenVmProvider.overrideWithValue(ChatScreenVM(
            selectedBase: base,
            currentUser: const User(id: UserId('u1'), nickname: 'kiddo'),
            messages: const [],
            isLoading: false,
            error: null,
            canSendMessage: true,
          )),
          chatControllerProvider.overrideWith((ref) => ChatController(
                SendMessage(
                  _EmptyChatRepo(),
                  stagingStorage: _UnusedMediaStorage(),
                  cloudStorage: _UnusedMediaStorage(),
                ),
                StreamMessages(_EmptyChatRepo()),
                outbox: ChatOutboxRepositoryImpl(
                  local: InMemoryChatOutboxDataSource(),
                ),
              )),
          effectiveSelectedBaseProvider.overrideWith((ref) => null),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    expect(find.text('Chat - Base 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Call'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Connecting…'), findsOneWidget);

    gate.complete(const Left(MicrophonePermissionFailure()));
    // The page transition outlasts one long pump, and pumpAndSettle would
    // also run out the 6s failure snackbar.
    for (var i = 0;
        i < 40 && find.text('Connecting…').evaluate().isNotEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(router.state.uri.path, '/chat');
    expect(find.text('Chat - Base 1'), findsOneWidget);
    expect(find.text('Connecting…'), findsNothing);
    expect(
      find.text('MoonBase needs microphone access to join calls.'),
      findsOneWidget,
    );
    expect(find.text('Open settings'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(openedSettings, 1);
  });

  testWidgets(
      'CameraPermissionFailure shows the Open settings snackbar on chat',
      (tester) async {
    var openedSettings = 0;
    openAppSettingsHandler = () async {
      openedSettings += 1;
      return true;
    };
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [
      CallParticipant(
        userId: UserId('alice'),
        displayName: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
      ),
    ];
    harness.media.cameraError = const CameraPermissionFailure();
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('alice'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    harness.start();

    final base = Base(
      id: const BaseId('b1'),
      name: 'Base 1',
      ownerUserId: const UserId('u1'),
      createdAt: DateTime.utc(2026),
    );
    final router = GoRouter(
      initialLocation: '/chat',
      routes: [
        GoRoute(path: '/chat', builder: (_, __) => const ChatScreen()),
        GoRoute(
          path: callRoutePath,
          builder: (_, state) => CallScreen(
            baseId: state.pathParameters['baseId']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          reactionRepositoryProvider.overrideWithValue(
            ReactionRepositoryImpl(source: InMemoryReactionDataSource()),
          ),
          chatScreenVmProvider.overrideWithValue(ChatScreenVM(
            selectedBase: base,
            currentUser: const User(id: UserId('u1'), nickname: 'kiddo'),
            messages: const [],
            isLoading: false,
            error: null,
            canSendMessage: true,
          )),
          chatControllerProvider.overrideWith((ref) => ChatController(
                SendMessage(
                  _EmptyChatRepo(),
                  stagingStorage: _UnusedMediaStorage(),
                  cloudStorage: _UnusedMediaStorage(),
                ),
                StreamMessages(_EmptyChatRepo()),
                outbox: ChatOutboxRepositoryImpl(
                  local: InMemoryChatOutboxDataSource(),
                ),
              )),
          effectiveSelectedBaseProvider.overrideWith((ref) => null),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    router.push(callLocation(harness.scope.id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Connected'), findsOneWidget);

    await tester.tap(find.byKey(const Key('call-camera')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Chat stays mounted under the call route, so both Scaffolds paint the
    // same messenger snackbar (finds ≥1). The painted action can sit past
    // the default test surface; invoke onPressed directly.
    expect(
      find.text('MoonBase needs camera access for video.'),
      findsAtLeastNWidgets(1),
    );
    final openSettings = find.widgetWithText(SnackBarAction, 'Open settings');
    expect(openSettings, findsAtLeastNWidgets(1));

    tester.widget<SnackBarAction>(openSettings.first).onPressed();
    await tester.pump();
    expect(openedSettings, 1);
  });
}
