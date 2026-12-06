import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/method_channel_chat_notification_tray.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('clearBase sends baseId on moonbase/chat_notifications', () async {
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('moonbase/chat_notifications'),
      (MethodCall call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('moonbase/chat_notifications'),
        null,
      );
    });

    final MethodChannelChatNotificationTray tray =
        MethodChannelChatNotificationTray();
    await tray.clearBase('base1');

    expect(calls, hasLength(1));
    expect(calls.single.method, 'clearBase');
    expect(calls.single.arguments, <String, Object>{'baseId': 'base1'});
  });

  test('blank baseId does not invoke the channel', () async {
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('moonbase/chat_notifications'),
      (MethodCall call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('moonbase/chat_notifications'),
        null,
      );
    });

    await MethodChannelChatNotificationTray().clearBase('  ');
    expect(calls, isEmpty);
  });
}
