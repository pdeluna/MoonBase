import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/leave_base_dialog.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';
import '../../../../test_utils/mocks_bases.dart';

class _MockLocationRepository extends Mock implements LocationRepository {}

Base _base(String id) => Base(
      id: id.bid,
      name: id.toUpperCase(),
      ownerUserId: 'owner'.uid,
      createdAt: DateTime(2026),
    );

void main() {
  setUpAll(registerBasesFallbacks);

  final family = _base('family');
  final school = _base('school');
  final friends = _base('friends');

  late MockBaseRepository bases;
  late _MockLocationRepository locations;

  setUp(() {
    bases = MockBaseRepository();
    locations = _MockLocationRepository();
    when(() => locations.stopSharing(
          baseId: any(named: 'baseId'),
          uid: any(named: 'uid'),
        )).thenAnswer((_) async => const Right(null));
    when(() => bases.leaveBase(
          baseId: any(named: 'baseId'),
          userId: any(named: 'userId'),
        )).thenAnswer((_) async => const Right(null));
    when(() => bases.setLastAccessedBase(
          userId: any(named: 'userId'),
          baseId: any(named: 'baseId'),
        )).thenAnswer((_) async => const Right(null));
    when(() => bases.clearLastAccessedBase(userId: any(named: 'userId')))
        .thenAnswer((_) async => const Right(null));
    when(() => bases.confirmServerReachable(baseId: any(named: 'baseId')))
        .thenAnswer((_) async => const Right(null));
  });

  /// Opens the dialog for [leaving] while the user is in [current], and
  /// returns the provider container once the base list has loaded.
  Future<ProviderContainer> openDialog(
    WidgetTester tester, {
    required Base current,
    required Base leaving,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          baseRepositoryProvider.overrideWithValue(bases),
          locationRepositoryProvider.overrideWithValue(locations),
          haltLiveLocationProvider.overrideWithValue((_) {}),
          releaseLiveLocationProvider.overrideWithValue((_) {}),
          basesListProvider.overrideWith(
            (ref) async => [family, school, friends],
          ),
          lastAccessedBaseProvider.overrideWith((ref) async => null),
          selectedBaseProvider.overrideWith((ref) => current),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => LeaveBaseDialog(
                    baseId: leaving.id.value,
                    baseName: leaving.name,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.text('open')),
    );
    // The sidebar keeps these loaded in the app.
    container.read(basesListProvider);
    container.read(lastAccessedBaseProvider);
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('leaving the base you are in clears selection and last-accessed',
      (tester) async {
    final container =
        await openDialog(tester, current: school, leaving: school);

    await tester.tap(find.byKey(const Key('leave-base-confirm')));
    await tester.pumpAndSettle();

    expect(find.byType(LeaveBaseDialog), findsNothing);
    expect(container.read(selectedBaseProvider), isNull);
    expect(container.read(lastAccessedPublishedProvider)?.base, isNull);
    verify(() => bases.clearLastAccessedBase(userId: 'me'.uid)).called(1);
    verifyNever(() => bases.setLastAccessedBase(
          userId: any(named: 'userId'),
          baseId: any(named: 'baseId'),
        ));
  });

  testWidgets('leaving another base keeps you where you are', (tester) async {
    final container =
        await openDialog(tester, current: friends, leaving: school);

    await tester.tap(find.byKey(const Key('leave-base-confirm')));
    await tester.pumpAndSettle();

    expect(find.byType(LeaveBaseDialog), findsNothing);
    expect(container.read(selectedBaseProvider), friends);
    verifyNever(() => bases.clearLastAccessedBase(
          userId: any(named: 'userId'),
        ));
    verifyNever(() => bases.setLastAccessedBase(
          userId: any(named: 'userId'),
          baseId: any(named: 'baseId'),
        ));
  });

  testWidgets('a failed leave keeps the dialog open and you in the base',
      (tester) async {
    when(() => bases.leaveBase(
              baseId: any(named: 'baseId'),
              userId: any(named: 'userId'),
            ))
        .thenAnswer((_) async => const Left(CacheFailure('Local data error')));
    final container =
        await openDialog(tester, current: school, leaving: school);

    await tester.tap(find.byKey(const Key('leave-base-confirm')));
    await tester.pumpAndSettle();

    expect(find.byType(LeaveBaseDialog), findsOneWidget);
    expect(container.read(selectedBaseProvider), school);
  });

  testWidgets('offline leave stays in the dialog and does not leave',
      (tester) async {
    when(() => bases.confirmServerReachable(baseId: any(named: 'baseId')))
        .thenAnswer((_) async => const Left(NetworkFailure('unavailable')));
    final container =
        await openDialog(tester, current: school, leaving: school);

    await tester.tap(find.byKey(const Key('leave-base-confirm')));
    await tester.pumpAndSettle();

    expect(find.byType(LeaveBaseDialog), findsOneWidget);
    expect(find.text(LeaveBaseDialog.needsConnectionCopy), findsOneWidget);
    expect(container.read(selectedBaseProvider), school);
    verifyNever(() => bases.leaveBase(
          baseId: any(named: 'baseId'),
          userId: any(named: 'userId'),
        ));
  });
}
