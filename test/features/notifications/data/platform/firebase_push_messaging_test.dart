import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/notifications/data/platform/firebase_push_messaging.dart';

void main() {
  test('returns the APNs token once it arrives', () async {
    var calls = 0;

    final String? token = await waitForApnsToken(
      () async {
        calls += 1;
        return calls < 3 ? null : 'apns-1';
      },
      interval: Duration.zero,
    );

    expect(token, 'apns-1');
    expect(calls, 3);
  });

  test('returns null when the APNs token never arrives', () async {
    var calls = 0;

    final String? token = await waitForApnsToken(
      () async {
        calls += 1;
        return null;
      },
      interval: Duration.zero,
      attempts: 4,
    );

    expect(token, isNull);
    expect(calls, 4);
  });
}