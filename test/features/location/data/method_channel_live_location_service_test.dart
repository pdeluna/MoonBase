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

    await service.start(
      title: 'Sharing live location with Family',
      body: 'Turns off after 2 hours without moving',
    );
    await service.stop();

    expect(calls.map((call) => call.method).toList(), ['start', 'stop']);
    expect(
      calls.first.arguments,
      {
        'title': 'Sharing live location with Family',
        'body': 'Turns off after 2 hours without moving',
      },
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

  test('a start that throws tells the listener', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'start_failed');
    });
    var failed = 0;
    final service = MethodChannelLiveLocationService(
      channel: channel,
      isAndroid: true,
    );
    service.listenForStop(() {}, onStartFailed: () => failed++);

    await service.start(
      title: 'Sharing live location with Family',
      body: 'Turns off after 2 hours without moving',
    );

    expect(failed, 1);
  });

  test('a start failure and blocked notifications reach the listener',
      () async {
    var failed = 0;
    var blocked = 0;
    final service = MethodChannelLiveLocationService(
      channel: channel,
      isAndroid: true,
    );
    service.listenForStop(
      () {},
      onStartFailed: () => failed++,
      onNotificationsBlocked: () => blocked++,
    );

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await messenger.handlePlatformMessage(
      liveLocationChannelName,
      channel.codec.encodeMethodCall(const MethodCall('startFailed')),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      liveLocationChannelName,
      channel.codec.encodeMethodCall(const MethodCall('notificationsBlocked')),
      (_) {},
    );

    expect(failed, 1);
    expect(blocked, 1);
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

    await service.start(
      title: 'Sharing live location with Family',
      body: 'Turns off after 2 hours without moving',
    );
    await service.stop();

    expect(calls, isEmpty);
  });
}
