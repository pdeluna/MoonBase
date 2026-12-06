import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/chat_mute_remote_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/member_call_settings_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/data/repositories/chat_mute_repository_impl.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';

const BaseId _baseId = BaseId('base-1');
const UserId _bob = UserId('bob');

void main() {
  test('watch maps chatMutedUntil from the memberSettings doc', () async {
    final _MemorySource source = _MemorySource();
    final ChatMuteRepositoryImpl repository = ChatMuteRepositoryImpl(
      source: source,
      remote: _FakeRemote(),
    );

    expect(
      await repository.watch(baseId: _baseId, userId: _bob).first,
      ChatMuteSettings.none,
    );

    final DateTime until = DateTime.utc(2026, 6, 1, 15);
    source.next = <String, dynamic>{'chatMutedUntil': until};
    expect(
      (await repository.watch(baseId: _baseId, userId: _bob).first).mutedUntil,
      until,
    );
  });

  test('setMute calls the remote with the wire choice', () async {
    final _FakeRemote remote = _FakeRemote();
    final ChatMuteRepositoryImpl repository = ChatMuteRepositoryImpl(
      source: _MemorySource(),
      remote: remote,
    );

    final result = await repository.setMute(
      baseId: _baseId,
      choice: ChatMuteChoice.hour2,
    );

    expect(result.isRight, isTrue);
    expect(remote.lastBaseId, 'base-1');
    expect(remote.lastChoice, 2);
  });

  test('invalid-argument becomes ValidationFailure', () async {
    final ChatMuteRepositoryImpl repository = ChatMuteRepositoryImpl(
      source: _MemorySource(),
      remote: _FakeRemote(
        error: FirebaseFunctionsException(
          code: 'invalid-argument',
          message: 'invalid-mute-request',
        ),
      ),
    );

    final result = await repository.setMute(
      baseId: _baseId,
      choice: ChatMuteChoice.off,
    );
    expect(result.isLeft, isTrue);
    result.match(
      (Failure failure) => expect(failure, isA<ValidationFailure>()),
      (_) => fail('expected Left'),
    );
  });
}

class _MemorySource implements MemberCallSettingsDataSource {
  Map<String, dynamic>? next;

  @override
  Stream<Map<String, dynamic>?> watch({
    required String baseId,
    required String uid,
  }) async* {
    yield next;
  }

  @override
  Future<void> set({
    required String baseId,
    required String uid,
    required Map<String, Object?> data,
  }) async {}
}

class _FakeRemote implements ChatMuteRemoteDataSource {
  _FakeRemote({this.error});

  final FirebaseFunctionsException? error;
  String? lastBaseId;
  Object? lastChoice;

  @override
  Future<void> setChatMute({
    required String baseId,
    required Object choice,
  }) async {
    final FirebaseFunctionsException? err = error;
    if (err != null) throw err;
    lastBaseId = baseId;
    lastChoice = choice;
  }
}
