import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/chat/presentation/screens/chat_screen.dart';
import 'package:moonbase_skeleton/legacy/screens/profile_screen.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/auth/presentation/controllers/auth_controller.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart'
    as refactored;
import 'package:moonbase_skeleton/features/bases/presentation/widgets/refactored_swipable_sidebar.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/providers/calendar_home_vm_provider.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/calendar_home_actions.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/calendar_home_view.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/widgets/call_notification_permission_prompt.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_auto_refresh_host.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_tab.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final pages = const [
    CalendarHomeView(),
    ChatScreen(),
    LocationTab(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    // ref.listen does not replay the current value, and this screen may
    // mount after a tap already stored the chats tab.
    final int? pending = ref.read(pendingHomeTabProvider);
    if (pending != null && pending >= 0 && pending < pages.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(homeTabIndexProvider.notifier).state = pending;
        ref.read(pendingHomeTabProvider.notifier).state = null;
      });
    }
  }

  void _showPendingTab(int tab) {
    if (!mounted) return;
    if (tab >= 0 && tab < pages.length) {
      ref.read(homeTabIndexProvider.notifier).state = tab;
    }
    ref.read(pendingHomeTabProvider.notifier).state = null;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int?>(pendingHomeTabProvider, (int? previous, int? next) {
      if (next == null) return;
      _showPendingTab(next);
    });
    final int tab = ref.watch(homeTabIndexProvider);
    final user = ref.watch(currentUserProvider).valueOrNull;
    final selectedBase = ref.watch(refactored.effectiveSelectedBaseProvider);
    final calendarVm = ref.watch(calendarHomeVmProvider);
    final nickname = user?.nickname ?? 'Guest';
    final baseName = selectedBase?.name ?? 'No Base Selected';

    return RefactoredSwipableBaseSidebar(
      child: Scaffold(
        appBar: AppBar(
          leading: selectedBase != null
              ? Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: Text(
                      selectedBase.name[0].toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: CircleAvatar(
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Icon(
                      Icons.home_work_outlined,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MoonBase - $nickname'),
              if (selectedBase != null)
                Text(
                  baseName,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
            ],
          ),
          actions: [
            IconButton(
              onPressed: () {
                // Same provider as the app bar title, which falls back to
                // the last-accessed base on launch.
                final selectedBase =
                    ref.read(refactored.effectiveSelectedBaseProvider);
                if (selectedBase != null) {
                  context.go('/invites');
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please select a base first')),
                  );
                }
              },
              icon: const Icon(Icons.group_add),
              tooltip: 'Manage Invites',
            ),
            // Notification bell hidden until notifications ship (D-13).
            IconButton(
              onPressed: () async {
                ref.read(refactored.selectedBaseProvider.notifier).state = null;
                await ref.read(authControllerProvider.notifier).logout();
                if (context.mounted) context.go('/login');
              },
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            pages[tab],
            Positioned(
              left: 0,
              top: 0,
              width: 0,
              height: 0,
              child: CallNotificationPermissionGate(
                baseSelected: selectedBase != null,
              ),
            ),
            const Positioned(
              left: 0,
              top: 0,
              width: 0,
              height: 0,
              child: LocationAutoRefreshHost(),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) {
            ref.read(homeTabIndexProvider.notifier).state = i;
          },
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Home'),
            NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline),
                selectedIcon: Icon(Icons.chat_bubble),
                label: 'Chats'),
            NavigationDestination(
                icon: Icon(Icons.location_on_outlined),
                selectedIcon: Icon(Icons.location_on),
                label: 'Location'),
            NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile'),
          ],
        ),
        // "Add event" only on the Home tab, only when the creation policy
        // allows this user (CreateEvent re-checks; rules enforce).
        floatingActionButton: tab == 0 && canShowAddEventFab(calendarVm)
            ? FloatingActionButton.extended(
                key: const Key('home-add-event-fab'),
                onPressed: () => showEventEditor(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('Add event'),
              )
            : null,
      ),
    );
  }
}
