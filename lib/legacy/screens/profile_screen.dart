import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:moonbase_skeleton/core/debug/developer_settings.dart';
import 'package:moonbase_skeleton/features/auth/presentation/confirm_sign_out.dart';
import 'package:moonbase_skeleton/features/auth/presentation/controllers/auth_controller.dart'
    as auth_controller;
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart'
    show currentUserProvider;
import 'package:moonbase_skeleton/features/auth/presentation/providers/user_color_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/answer_without_unlocking_switch.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/call_sounds_switch.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/widgets/call_alerts_switch.dart';
import 'package:moonbase_skeleton/features/theme/presentation/providers/theme_providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ref.watch(currentUserProvider).valueOrNull;
    final bases = ref.watch(basesListProvider).asData?.value;
    final userColor = ref.watch(currentUserColorProvider);
    final userTextColor = ref.watch(currentUserTextColorProvider);

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 24),
          CircleAvatar(
            radius: 40,
            backgroundColor: userColor,
            child: Text(
              user?.nickname.substring(0, 1).toUpperCase() ?? '?',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: userTextColor,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              user?.nickname ?? 'Guest',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Privacy'),
            subtitle: const Text('Your circle is invite-only.'),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            onTap: () {},
          ),

          // Appearance
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode),
            title: const Text('Dark Mode'),
            value: isDark,
            onChanged: (value) async {
              // Update theme using the theme controller
              ref.read(themeControllerProvider.notifier).set(
                    value ? ThemeMode.dark : ThemeMode.light,
                  );
            },
          ),
          const CallSoundsSwitch(),
          if (defaultTargetPlatform == TargetPlatform.android)
            const AnswerWithoutUnlockingSwitch(),
          if (bases != null && bases.isNotEmpty) ...[
            const ListTile(
              title: Text(
                'Call started alerts',
                key: Key('call-alerts-section'),
              ),
              subtitle: Text('When someone starts a call'),
            ),
            for (final base in bases)
              CallAlertsSwitch(
                baseId: base.id,
                baseName: base.name,
              ),
          ],
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Log out'),
            onTap: () async {
              final confirmed = await confirmSignOut(context);
              if (!confirmed || !context.mounted) return;
              ref.read(selectedBaseProvider.notifier).state = null;
              await ref
                  .read(auth_controller.authControllerProvider.notifier)
                  .logout();
              if (context.mounted) context.go('/login');
            },
          ),
          const DeveloperSettingsSection(),
        ],
      ),
    );
  }
}

/// Debug-only developer switches. Hidden in release, and it does not read
/// the preference then. Further debug switches can sit in this section.
class DeveloperSettingsSection extends ConsumerWidget {
  const DeveloperSettingsSection({super.key, this.debugMode = kDebugMode});

  /// Tests pass false. Production uses [kDebugMode].
  final bool debugMode;

  static const sectionTitle = 'Developer';
  static const shortLiveTitle = 'Short live-location test';
  static const shortLiveSubtitle =
      'Live turns off after 3 minutes still, updates every minute, 10-minute cap.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!debugMode) return const SizedBox.shrink();
    final on = ref.watch(developerSettingsProvider).shortLiveLocation;
    return Column(
      key: const Key('developer-section'),
      children: [
        const Divider(),
        const ListTile(title: Text(sectionTitle)),
        SwitchListTile(
          key: const Key('short-live-location-switch'),
          secondary: const Icon(Icons.timer_outlined),
          title: const Text(shortLiveTitle),
          subtitle: const Text(shortLiveSubtitle),
          value: on,
          onChanged: (value) {
            ref
                .read(developerSettingsProvider.notifier)
                .setShortLiveLocation(value);
          },
        ),
      ],
    );
  }
}
