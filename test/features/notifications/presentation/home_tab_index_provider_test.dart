import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';

void main() {
  test('homeTabIndexProvider resets to 0 when the signed-in user changes', () {
    final signedIn = StateProvider<AsyncValue<UserId?>>(
      (ref) => const AsyncData<UserId?>(UserId('alice')),
    );
    final container = ProviderContainer(
      overrides: [
        signedInUserIdProvider.overrideWith((ref) => ref.watch(signedIn)),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(homeTabIndexProvider), 0);
    container.read(homeTabIndexProvider.notifier).state = 2;
    expect(container.read(homeTabIndexProvider), 2);

    container.read(signedIn.notifier).state =
        const AsyncData<UserId?>(UserId('bob'));
    expect(container.read(homeTabIndexProvider), 0);
  });
}
