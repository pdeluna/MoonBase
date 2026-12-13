import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/domain/repositories/auth_repository.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/get_current_user.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/sign_in.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/sign_out.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/sign_up.dart';
import 'package:moonbase_skeleton/features/auth/presentation/controllers/auth_controller.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/providers/calendar_home_vm_provider.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/viewmodels/calendar_home_vm.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_notification_providers.dart';
import 'package:moonbase_skeleton/legacy/screens/home_screen.dart';
import 'package:moonbase_skeleton/legacy/screens/profile_screen.dart';

const _bob = User(id: UserId('bob'), nickname: 'Bob');

Base _family() => Base(
      id: 'family'.bid,
      name: 'Family',
      ownerUserId: 'bob'.uid,
      createdAt: DateTime.utc(2026),
    );

class _Repo implements AuthRepository {
  @override
  Future<Either<Failure, User>> signUp({
    required String email,
    required String password,
    required String nickname,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<Either<Failure, User>> signIn({
    required String email,
    required String password,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<Either<Failure, void>> signOut() async => const Right(null);

  @override
  Future<Either<Failure, User?>> getCurrentUser() {
    throw UnimplementedError();
  }
}

class _CountingAuth extends AuthController {
  _CountingAuth()
      : super(
          GetCurrentUser(_Repo()),
          SignUp(_Repo()),
          SignIn(_Repo()),
          SignOut(_Repo()),
        );

  var logouts = 0;

  @override
  Future<void> logout() async {
    logouts += 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CountingAuth auth;
  late SharedPreferences prefs;

  setUp(() async {
    auth = _CountingAuth();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  Future<ProviderContainer> pumpProfile(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, __) => const ProfileScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (_, __) => const Scaffold(body: Text('signed-out')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          currentUserProvider.overrideWith(
            (ref) => const AsyncData<User?>(_bob),
          ),
          authControllerProvider.overrideWith((ref) => auth),
          basesListProvider.overrideWith((ref) async => <Base>[]),
          selectedBaseProvider.overrideWith((ref) => _family()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.text('Log out')));
  }

  testWidgets('Cancel leaves the session alone', (tester) async {
    final container = await pumpProfile(tester);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out of MoonBase?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Sign out of MoonBase?'), findsNothing);
    expect(find.text('Log out'), findsOneWidget);
    expect(auth.logouts, 0);
    expect(container.read(selectedBaseProvider)?.name, 'Family');
  });

  testWidgets('Sign out calls logout once', (tester) async {
    final container = await pumpProfile(tester);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(auth.logouts, 1);
    expect(find.text('signed-out'), findsOneWidget);
    expect(container.read(selectedBaseProvider), isNull);
  });

  testWidgets('home app bar has no sign-out action', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          currentUserProvider.overrideWith(
            (ref) => const AsyncData<User?>(_bob),
          ),
          authControllerProvider.overrideWith((ref) => auth),
          basesListProvider.overrideWith((ref) async => <Base>[]),
          lastAccessedBaseProvider.overrideWith((ref) async => null),
          homeTabIndexProvider.overrideWith((ref) => 3),
          calendarHomeVmProvider.overrideWith(
            (ref) => const CalendarHomeVM.noBase(
              basesState: CalendarBasesState.empty,
              hasBases: false,
              currentUser: _bob,
              todayKey: DayKey(2026, 12, 12),
            ),
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.logout_rounded), findsNothing);
    expect(find.text('Log out'), findsOneWidget);
  });
}
