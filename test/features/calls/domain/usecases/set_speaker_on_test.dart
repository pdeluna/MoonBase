import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_speaker_on.dart';

class _MockCallMediaSession extends Mock implements CallMediaSession {}

void main() {
  late _MockCallMediaSession media;
  late SetSpeakerOn useCase;

  setUp(() {
    media = _MockCallMediaSession();
    useCase = SetSpeakerOn(media);
  });

  test('on is passed through to the session', () async {
    when(() => media.setSpeakerOn(any())).thenAnswer((_) async {});

    final on = await useCase(const SetSpeakerOnParams(on: true));
    final off = await useCase(const SetSpeakerOnParams(on: false));

    expect(on, isA<Right<Failure, Unit>>());
    expect(off, isA<Right<Failure, Unit>>());
    verify(() => media.setSpeakerOn(true)).called(1);
    verify(() => media.setSpeakerOn(false)).called(1);
  });

  test('a throw from setSpeakerOn is a Left', () async {
    when(() => media.setSpeakerOn(any())).thenThrow(Exception('route'));

    final result = await useCase(const SetSpeakerOnParams(on: true));

    expect(result, isA<Left<Failure, Unit>>());
    verify(() => media.setSpeakerOn(true)).called(1);
  });
}
