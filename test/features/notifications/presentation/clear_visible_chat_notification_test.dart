import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_tray.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_notification_providers.dart';

void main() {
  test('clearVisibleChatNotificationProvider clears when a base becomes visible',
      () async {
    final _FakeTray tray = _FakeTray();
    final StateProvider<String?> visible = StateProvider<String?>((ref) => null);
    final container = ProviderContainer(
      overrides: [
        chatNotificationTrayProvider.overrideWithValue(tray),
        visibleChatBaseIdProvider.overrideWith((ref) => ref.watch(visible)),
      ],
    );
    addTearDown(container.dispose);

    container.read(clearVisibleChatNotificationProvider);
    expect(tray.cleared, isEmpty);

    container.read(visible.notifier).state = 'base1';
    await pumpEventQueue();
    expect(tray.cleared, <String>['base1']);

    container.read(visible.notifier).state = null;
    await pumpEventQueue();
    expect(tray.cleared, <String>['base1']);
  });
}

class _FakeTray implements ChatNotificationTray {
  final List<String> cleared = <String>[];

  @override
  Future<void> clearBase(String baseId) async {
    cleared.add(baseId);
  }
}
