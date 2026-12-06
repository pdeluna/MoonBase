import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/viewmodels/sidebar_vm.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_mute_providers.dart';

void main() {
  test('timed mute clears the tile icon when it expires', () {
    fakeAsync((async) {
      final Base base = Base(
        id: const BaseId('base1'),
        name: 'Family',
        ownerUserId: const UserId('bob'),
        createdAt: DateTime.utc(2024, 1, 1),
      );
      final DateTime until = clock.now().add(const Duration(hours: 1));
      final container = ProviderContainer(
        overrides: [
          currentUserIdProvider.overrideWithValue('bob'),
          sidebarVmProvider.overrideWithValue(
            SidebarVM(
              bases: <Base>[base],
              selectedBase: null,
              isLoading: false,
              hasError: false,
              errorMessage: null,
            ),
          ),
          chatMuteSettingsProvider(base.id).overrideWith(
            (ref) => Stream<ChatMuteSettings>.value(
              ChatMuteSettings(mutedUntil: until),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // StreamProvider settles to AsyncData.
      container.read(chatMuteSettingsProvider(base.id));
      async.flushMicrotasks();

      expect(
        container.read(baseTileVmProvider(base.id.value))?.isChatMuted,
        isTrue,
      );

      async.elapse(const Duration(hours: 1));
      async.flushMicrotasks();

      expect(
        container.read(baseTileVmProvider(base.id.value))?.isChatMuted,
        isFalse,
      );
    });
  });
}
