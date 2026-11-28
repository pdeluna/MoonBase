import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_repository.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/join_call.dart';

class _MockCallRepository extends Mock implements CallRepository {}

class _MockCallMediaSession extends Mock implements CallMediaSession {}

void main() {
  const ticket = CallTicket(
    callId: 'call1',
    url: 'wss://example.livekit.cloud',
    token: 'token',
  );
  final scope = CallScope.base('base1'.bid);
  const callId = CallId('call1');

  late _MockCallRepository repo;
  late _MockCallMediaSession media;
  late JoinCall useCase;

  setUp(() {
    repo = _MockCallRepository();
    media = _MockCallMediaSession();
    useCase = JoinCall(repo, media);
  });

  test('a repository Left is returned and connect is not called', () async {
    const failure = CallEndedFailure();
    when(() => repo.joinCall(scope, callId: null)).thenAnswer(
      (_) async => const Left(failure),
    );

    final result = await useCase(JoinCallParams(scope: scope));

    expect(result, isA<Left<Failure, CallTicket>>());
    result.match(
      (actual) {
        expect(actual, isA<CallEndedFailure>());
        expect(actual.message, 'This call has ended.');
      },
      (_) => fail('expected Left'),
    );
    verify(() => repo.joinCall(scope, callId: null)).called(1);
    verifyNever(() => media.connect(ticket));
  });

  test('a thrown CallConnectFailure is returned and the ticket is not', () async {
    const failure = CallConnectFailure();
    when(() => repo.joinCall(scope, callId: callId)).thenAnswer(
      (_) async => const Right(ticket),
    );
    when(() => media.connect(ticket)).thenThrow(failure);

    final result = await useCase(JoinCallParams(scope: scope, callId: callId));

    expect(result, const Left<Failure, CallTicket>(failure));
    verify(() => media.connect(ticket)).called(1);
  });

  test('a thrown exception becomes the mapped failure', () async {
    when(() => repo.joinCall(scope, callId: null)).thenAnswer(
      (_) async => const Right(ticket),
    );
    when(() => media.connect(ticket)).thenThrow(Exception('socket'));

    final result = await useCase(JoinCallParams(scope: scope));

    result.match(
      (failure) {
        expect(failure, isA<UnknownFailure>());
        expect(failure.message, 'Exception: socket');
      },
      (_) => fail('expected Left'),
    );
    verify(() => media.connect(ticket)).called(1);
  });

  test('success connects once and returns the ticket', () async {
    when(() => repo.joinCall(scope, callId: callId)).thenAnswer(
      (_) async => const Right(ticket),
    );
    when(() => media.connect(ticket)).thenAnswer((_) async {});

    final result = await useCase(JoinCallParams(scope: scope, callId: callId));

    expect(result, const Right<Failure, CallTicket>(ticket));
    verify(() => repo.joinCall(scope, callId: callId)).called(1);
    verify(() => media.connect(ticket)).called(1);
    verifyNoMoreInteractions(media);
  });
}
