import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_room_call_media_driver.dart';

void main() {
  test('a video source is on only when published and unmuted', () {
    expect(isVideoTrackOn(published: false, muted: false), isFalse);
    expect(isVideoTrackOn(published: true, muted: false), isTrue);
    expect(isVideoTrackOn(published: true, muted: true), isFalse);
  });

  test('Android and iOS getUserMedia denial is the raw NotAllowedError string',
      () {
    expect(
      isCameraAccessDenied(
        'Unable to getUserMedia: getUserMedia(): DOMException, NotAllowedError',
      ),
      isTrue,
    );
    expect(
      isCameraAccessDenied('Unable to getUserMedia: NotAllowedError'),
      isTrue,
    );
  });

  test('a PlatformException with code deviceAccessDenied is a denial', () {
    expect(
      isCameraAccessDenied(
        PlatformException(
          code: 'deviceAccessDenied',
          message: 'Camera permission was denied.',
        ),
      ),
      isTrue,
    );
  });

  test('unrelated media errors are not camera denials', () {
    expect(isCameraAccessDenied(Exception('NotAllowedError')), isFalse);
    expect(
      isCameraAccessDenied(
        'Unable to getUserMedia: getUserMedia(): DOMException, NotReadableError',
      ),
      isFalse,
    );
    expect(
      isCameraAccessDenied(
        PlatformException(
          code: 'audioSessionConfigureFailed',
          message: 'NotAllowedError',
        ),
      ),
      isFalse,
    );
  });
}
