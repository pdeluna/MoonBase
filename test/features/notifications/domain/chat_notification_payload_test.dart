import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/notifications/domain/chat_notification_payload.dart';

void main() {
  test('round-trips base id and recipient uid', () {
    final String encoded = encodeChatNotificationPayload(
      baseId: 'base1',
      recipientUid: 'bob',
    );
    final ChatNotificationPayload? parsed =
        parseChatNotificationPayload(encoded);
    expect(parsed?.baseId, 'base1');
    expect(parsed?.recipientUid, 'bob');
    expect(chatNotificationBaseId(encoded), 'base1');
  });

  test('plain base id still opens chat with empty recipient', () {
    final ChatNotificationPayload? parsed =
        parseChatNotificationPayload('base1');
    expect(parsed?.baseId, 'base1');
    expect(parsed?.recipientUid, '');
    expect(chatNotificationBaseId('base1'), 'base1');
  });

  test('blank payload is null', () {
    expect(parseChatNotificationPayload(null), isNull);
    expect(parseChatNotificationPayload('  '), isNull);
  });
}
