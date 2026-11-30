import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_room_call_media_driver.dart';

void main() {
  test('a missing microphone publication is muted', () {
    expect(
      isMicrophoneTrackMuted(published: false, muted: false),
      isTrue,
    );
    expect(
      isMicrophoneTrackMuted(published: true, muted: false),
      isFalse,
    );
    expect(
      isMicrophoneTrackMuted(published: true, muted: true),
      isTrue,
    );
  });

  test('Android getUserMedia denial is the raw NotAllowedError string', () {
    expect(
      isMicrophoneAccessDenied(
        'Unable to getUserMedia: getUserMedia(): DOMException, NotAllowedError',
      ),
      isTrue,
    );
  });

  test('a PlatformException with code deviceAccessDenied is a denial', () {
    expect(
      isMicrophoneAccessDenied(
        PlatformException(
          code: 'deviceAccessDenied',
          message: 'Microphone permission was denied.',
        ),
      ),
      isTrue,
    );
  });

  test('iOS TrackCreateException messages for microphone permission match', () {
    const messages = [
      'Microphone permission was denied.',
      'Microphone permission is not granted.',
      'Microphone permission could not be requested because the app is not '
          'in the foreground. Request it while the app is active before '
          'enabling recording.',
      'Microphone permission is not granted (audio engine error -9000)',
    ];

    for (final message in messages) {
      expect(
        isMicrophoneAccessDenied(TrackCreateException(message)),
        isTrue,
        reason: message,
      );
    }
  });

  test('unrelated media errors are not microphone denials', () {
    expect(
      isMicrophoneAccessDenied(TrackCreateException('Failed to create track')),
      isFalse,
    );
    expect(isMicrophoneAccessDenied(Exception('NotAllowedError')), isFalse);
    expect(
      isMicrophoneAccessDenied(
        'Unable to getUserMedia: getUserMedia(): DOMException, NotReadableError',
      ),
      isFalse,
    );
    expect(
      isMicrophoneAccessDenied(
        PlatformException(
          code: 'audioSessionConfigureFailed',
          message: 'Microphone permission was denied.',
        ),
      ),
      isFalse,
    );
  });
}
