import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_game_remote_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_game_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';

class _FakeRemote implements ChatGameRemoteDataSource {
  Object? error;
  String? returnId;
  Map<String, Object?>? lastRequest;

  @override
  Future<String> playChatGame({
    required String baseId,
    required String requestId,
    required Map<String, Object?> request,
  }) async {
    lastRequest = request;
    final thrown = error;
    if (thrown != null) throw thrown;
    return returnId ?? requestId;
  }
}

FirebaseFunctionsException _functionsError(String code, String message) {
  // ignore: invalid_use_of_protected_member
  return FirebaseFunctionsException(code: code, message: message);
}

void main() {
  late _FakeRemote remote;
  late ChatGameRepositoryImpl repo;

  setUp(() {
    remote = _FakeRemote();
    repo = ChatGameRepositoryImpl(remote: remote);
  });

  test('success returns MessageId and records the wire request', () async {
    const requestId = MessageId('req-1');
    remote.returnId = requestId.value;

    final result = await repo.playOnServer(
      baseId: const BaseId('b1'),
      requestId: requestId,
      request: const PickRequest(options: ['Tacos', 'Pizza']),
    );

    expect(result, isA<Right<Failure, MessageId>>());
    expect(
      (result as Right<Failure, MessageId>).value,
      requestId,
    );
    expect(remote.lastRequest, {
      'kind': 'pick',
      'options': ['Tacos', 'Pizza'],
    });
  });

  test('invalid-argument → ValidationFailure with options copy', () async {
    remote.error = _functionsError('invalid-argument', 'invalid-game-request');

    final result = await repo.playOnServer(
      baseId: const BaseId('b1'),
      requestId: const MessageId('req-1'),
      request: const CoinFlipRequest(),
    );

    expect(result, isA<Left<Failure, MessageId>>());
    final failure = (result as Left<Failure, MessageId>).value;
    expect(failure, isA<ValidationFailure>());
    expect(failure.message, contains('Check the options'));
  });

  test('permission-denied → PermissionDeniedFailure', () async {
    remote.error = _functionsError('permission-denied', 'not-a-member');

    final result = await repo.playOnServer(
      baseId: const BaseId('b1'),
      requestId: const MessageId('req-1'),
      request: const CoinFlipRequest(),
    );

    expect(result, isA<Left<Failure, MessageId>>());
    expect(
      (result as Left<Failure, MessageId>).value,
      isA<PermissionDeniedFailure>(),
    );
  });

  test('unavailable → NetworkFailure', () async {
    remote.error = _functionsError('unavailable', 'backend down');

    final result = await repo.playOnServer(
      baseId: const BaseId('b1'),
      requestId: const MessageId('req-1'),
      request: const CoinFlipRequest(),
    );

    expect(result, isA<Left<Failure, MessageId>>());
    expect(
      (result as Left<Failure, MessageId>).value,
      isA<NetworkFailure>(),
    );
  });

  group('parsePlayChatGameResponse', () {
    test('empty messageId throws FormatException', () {
      expect(
        () => parsePlayChatGameResponse({'messageId': ''}),
        throwsA(isA<FormatException>()),
      );
    });

    test('non-empty messageId returns the id', () {
      expect(parsePlayChatGameResponse({'messageId': 'abc'}), 'abc');
    });
  });
}
