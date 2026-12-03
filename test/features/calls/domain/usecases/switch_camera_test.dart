import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/switch_camera.dart';

class _MockCallMediaSession extends Mock implements CallMediaSession {}

void main() {
  late _MockCallMediaSession media;
  late SwitchCamera useCase;

  setUp(() {
    media = _MockCallMediaSession();
    useCase = SwitchCamera(media);
  });

  test('success reaches the session and returns Right', () async {
    when(() => media.switchCamera()).thenAnswer((_) async {});

    final result = await useCase(const NoParams());

    expect(result, isA<Right<Failure, Unit>>());
    verify(() => media.switchCamera()).called(1);
  });

  test('CameraPermissionFailure passes through as Left', () async {
    when(() => media.switchCamera()).thenThrow(const CameraPermissionFailure());

    final result = await useCase(const NoParams());

    expect(result, isA<Left<Failure, Unit>>());
    expect(
      (result as Left<Failure, Unit>).value,
      isA<CameraPermissionFailure>(),
    );
    verify(() => media.switchCamera()).called(1);
  });
}
