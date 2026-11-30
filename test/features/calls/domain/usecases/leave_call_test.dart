import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/leave_call.dart';

class _MockCallMediaSession extends Mock implements CallMediaSession {}

void main() {
  late _MockCallMediaSession media;
  late LeaveCall useCase;

  setUp(() {
    media = _MockCallMediaSession();
    useCase = LeaveCall(media);
  });

  test('leave delegates to the session', () async {
    when(() => media.leave()).thenAnswer((_) async {});

    final result = await useCase(const NoParams());

    expect(result, isA<Right<Failure, Unit>>());
    verify(() => media.leave()).called(1);
  });

  test('a throw from leave is a Left', () async {
    when(() => media.leave()).thenThrow(Exception('already gone'));

    final result = await useCase(const NoParams());

    result.match(
      (failure) => expect(failure, isA<UnknownFailure>()),
      (_) => fail('expected Left'),
    );
    verify(() => media.leave()).called(1);
  });
}
