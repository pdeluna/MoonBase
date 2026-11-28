import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_muted.dart';

class _MockCallMediaSession extends Mock implements CallMediaSession {}

void main() {
  late _MockCallMediaSession media;
  late SetMuted useCase;

  setUp(() {
    media = _MockCallMediaSession();
    useCase = SetMuted(media);
  });

  test('muted true disables the microphone', () async {
    when(() => media.setMicEnabled(any())).thenAnswer((_) async {});

    final result = await useCase(const SetMutedParams(muted: true));

    expect(result, isA<Right<Failure, Unit>>());
    verify(() => media.setMicEnabled(false)).called(1);
  });

  test('muted false enables the microphone', () async {
    when(() => media.setMicEnabled(any())).thenAnswer((_) async {});

    final result = await useCase(const SetMutedParams(muted: false));

    expect(result, isA<Right<Failure, Unit>>());
    verify(() => media.setMicEnabled(true)).called(1);
  });

  test('a throw from setMicEnabled is a Left and does not succeed', () async {
    when(() => media.setMicEnabled(any())).thenThrow(Exception('audio'));

    final result = await useCase(const SetMutedParams(muted: true));

    expect(result, isA<Left<Failure, Unit>>());
    verify(() => media.setMicEnabled(false)).called(1);
  });
}
