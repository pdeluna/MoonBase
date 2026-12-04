import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_auth_leave.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';

void main() {
  late _Media media;
  late StateProvider<AsyncValue<User?>> session;

  ProviderContainer listen(AsyncValue<User?> initial) {
    session = StateProvider<AsyncValue<User?>>((ref) => initial);
    final container = ProviderContainer(overrides: [
      currentUserProvider.overrideWith((ref) => ref.watch(session)),
      callMediaSessionProvider.overrideWithValue(media),
    ]);
    addTearDown(container.dispose);
    container.read(callAuthLeaveProvider);
    return container;
  }

  setUp(() => media = _Media());

  test('user to null leaves', () async {
    final container = listen(AsyncData(_user('a', 'Ada')));

    container.read(session.notifier).state = const AsyncData(null);
    await pumpEventQueue();

    expect(media.leaves, 1);
  });

  test('uid A to uid B leaves once, including a loading frame', () async {
    final container = listen(AsyncData(_user('a', 'Ada')));

    container.read(session.notifier).state = const AsyncLoading();
    await pumpEventQueue();
    expect(media.leaves, 0);

    container.read(session.notifier).state = AsyncData(_user('b', 'Bea'));
    await pumpEventQueue();

    expect(media.leaves, 1);
  });

  test('null to a user does not leave', () async {
    final container = listen(const AsyncData(null));

    container.read(session.notifier).state = AsyncData(_user('a', 'Ada'));
    await pumpEventQueue();

    expect(media.leaves, 0);
  });

  test('the same uid does not leave, including a nickname change', () async {
    final container = listen(AsyncData(_user('a', 'Ada')));

    container.read(session.notifier).state =
        AsyncData(_user('a', 'Ada Lovelace'));
    await pumpEventQueue();

    expect(media.leaves, 0);
  });

  test('loading and error do not leave', () async {
    final container = listen(AsyncData(_user('a', 'Ada')));

    container.read(session.notifier).state = const AsyncLoading();
    await pumpEventQueue();
    container.read(session.notifier).state =
        AsyncError(Exception('sign-in failed'), StackTrace.empty);
    await pumpEventQueue();

    expect(media.leaves, 0);
  });
}

User _user(String id, String nickname) => User(id: id.uid, nickname: nickname);

/// Counts [leave] and returns. An idle session does the same.
class _Media implements CallMediaSession {
  int leaves = 0;

  @override
  Future<void> leave() async {
    leaves++;
  }

  @override
  CallSessionSnapshot get current => throw UnimplementedError();

  @override
  Stream<CallSessionSnapshot> get snapshots => throw UnimplementedError();

  @override
  List<CallParticipant> get currentParticipants => throw UnimplementedError();

  @override
  Stream<List<CallParticipant>> get participants => throw UnimplementedError();

  @override
  Future<void> connect(CallTicket ticket) => throw UnimplementedError();

  @override
  Future<void> setMicEnabled(bool enabled) => throw UnimplementedError();

  @override
  Future<void> setSpeakerOn(bool on) => throw UnimplementedError();

  @override
  Future<void> setCameraEnabled(bool enabled) => throw UnimplementedError();

  @override
  Future<void> switchCamera() => throw UnimplementedError();
}
