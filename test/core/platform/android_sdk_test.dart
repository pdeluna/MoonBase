import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/platform/android_sdk.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(androidSdkChannelName);

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('reads androidSdkInt from moonbase/device', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls += 1;
      expect(call.method, 'androidSdkInt');
      return 34;
    });

    expect(await const MethodChannelAndroidSdk().sdkInt, 34);
    expect(calls, 1);
  });

  test('returns 0 off Android without calling the channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls += 1;
      return 99;
    });

    expect(await const MethodChannelAndroidSdk().sdkInt, 0);
    expect(calls, 0);
  });
}
