import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/chat_push.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/local_chat_notification_presenter.dart';

void main() {
  test('concurrent ensureInitialized calls initialize once with the BG entry',
      () async {
    var initializeCount = 0;
    InitializationSettings? seenSettings;
    DidReceiveBackgroundNotificationResponseCallback? background;
    DidReceiveNotificationResponseCallback? foreground;

    final LocalChatNotificationPresenter presenter =
        LocalChatNotificationPresenter(
      initialize: ({
        required InitializationSettings settings,
        DidReceiveNotificationResponseCallback?
            onDidReceiveNotificationResponse,
        DidReceiveBackgroundNotificationResponseCallback?
            onDidReceiveBackgroundNotificationResponse,
      }) async {
        seenSettings = settings;
        initializeCount += 1;
        foreground = onDidReceiveNotificationResponse;
        background = onDidReceiveBackgroundNotificationResponse;
        await Future<void>.delayed(Duration.zero);
        return true;
      },
    );

    void onResponse(NotificationResponse response) {}
    presenter.setOnResponse(onResponse);

    // Binding path: setOnResponse then ensureInitialized, racing with shows.
    await Future.wait<void>(<Future<void>>[
      presenter.ensureInitialized(),
      presenter.ensureInitialized(),
      presenter.ensureInitialized(),
    ]);

    expect(initializeCount, 1);
    expect(seenSettings, same(kChatFlnInitializationSettings));
    expect(background, same(flnChatNotificationBackground));
    expect(foreground, same(onResponse));
  });
}
