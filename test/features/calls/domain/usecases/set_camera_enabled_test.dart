import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_camera_enabled.dart';

class _MockCallMediaSession extends Mock implements CallMediaSession {}

void main() {
  late _MockCallMediaSession media;
  late SetCameraEnabled useCase;

  setUp(() {
    media = _MockCallMediaSession();
    useCase = SetCameraEnabled(media);
  });

  test('enabled true turns the camera on', () async {
    when(() => media.setCameraEnabled(any())).thenAnswer((_) async {});

    final result = await useCase(const SetCameraEnabledParams(enabled: true));

    expect(result, isA<Right<Failure, Unit>>());
    verify(() => media.setCameraEnabled(true)).called(1);
  });

  test('enabled false turns the camera off', () async {
    when(() => media.setCameraEnabled(any())).thenAnswer((_) async {});

    final result = await useCase(const SetCameraEnabledParams(enabled: false));

    expect(result, isA<Right<Failure, Unit>>());
    verify(() => media.setCameraEnabled(false)).called(1);
  });

  test('CameraPermissionFailure passes through as Left', () async {
    when(() => media.setCameraEnabled(any()))
        .thenThrow(const CameraPermissionFailure());

    final result = await useCase(const SetCameraEnabledParams(enabled: true));

    expect(result, isA<Left<Failure, Unit>>());
    expect(
      (result as Left<Failure, Unit>).value,
      isA<CameraPermissionFailure>(),
    );
    verify(() => media.setCameraEnabled(true)).called(1);
  });
}
