import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/method_channel_call_foreground_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('moonbase/call_keep_alive');
  late List<String> methods;

  setUp(() => methods = []);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  void mock({bool failStart = false}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      if (call.method == 'start' && failStart) {
        throw PlatformException(code: 'start_failed', message: 'not allowed');
      }
      return null;
    });
  }

  test('calls start and stop', () async {
    mock();
    const service = MethodChannelCallForegroundService(channel: channel);

    await service.start();
    await service.stop();

    expect(methods, ['start', 'stop']);
  });

  test('a platform error from start is thrown', () {
    mock(failStart: true);
    const service = MethodChannelCallForegroundService(channel: channel);

    expect(service.start(), throwsA(isA<PlatformException>()));
  });
}
