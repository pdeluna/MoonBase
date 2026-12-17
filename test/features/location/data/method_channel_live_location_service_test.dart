import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/data/platform/method_channel_live_location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(liveLocationChannelName);
  late List<MethodCall> calls;

  setUp(() => calls = []);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('Android start sends the notification text and stop ends it', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = MethodChannelLiveLocationService(
      channel: channel,
      isAndroid: true,
    );

    await service.start(text: 'Sharing live location with Family until 14:30');
    await service.stop();

    expect(calls.map((call) => call.method).toList(), ['start', 'stop']);
    expect(
      calls.first.arguments,
      {'text': 'Sharing live location with Family until 14:30'},
    );
  });

  test('the notification Stop action reaches the listener', () async {
    var stops = 0;
    final service = MethodChannelLiveLocationService(
      channel: channel,
      isAndroid: true,
    );
    service.listenForStop(() => stops++);

    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      liveLocationChannelName,
      channel.codec.encodeMethodCall(const MethodCall('notificationStop')),
      (_) {},
    );

    expect(stops, 1);
  });

  test('iOS does not call the channel', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = MethodChannelLiveLocationService(
      channel: channel,
      isAndroid: false,
    );

    await service.start(text: 'Sharing live location with Family until 14:30');
    await service.stop();

    expect(calls, isEmpty);
  });
}
