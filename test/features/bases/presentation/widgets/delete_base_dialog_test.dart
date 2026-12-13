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
import 'package:moonbase_skeleton/features/bases/presentation/widgets/delete_base_dialog.dart';

import '../../../../test_utils/mocks_bases.dart';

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

  late MockBaseRepository bases;

  setUp(() {
    bases = MockBaseRepository();
    when(() => bases.deleteBase(
          baseId: any(named: 'baseId'),
          requesterUserId: any(named: 'requesterUserId'),
        )).thenAnswer((_) async => const Right(null));
    when(() => bases.clearLastAccessedBase(userId: any(named: 'userId')))
        .thenAnswer((_) async => const Right(null));
    when(() => bases.confirmServerReachable(baseId: any(named: 'baseId')))
        .thenAnswer((_) async => const Right(null));
    when(() => bases.setLastAccessedBase(
          userId: any(named: 'userId'),
          baseId: any(named: 'baseId'),
        )).thenAnswer((_) async => const Right(null));
  });

  Future<ProviderContainer> openDialog(
    WidgetTester tester, {
    required Base deleting,
    required List<Base> listed,
    Base? selected,
    Base? lastAccessed,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          baseRepositoryProvider.overrideWithValue(bases),
          basesListProvider.overrideWith((ref) async => listed),
          lastAccessedBaseProvider.overrideWith((ref) async => lastAccessed),
          selectedBaseProvider.overrideWith((ref) => selected),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => DeleteBaseDialog(
                    baseId: deleting.id.value,
                    baseName: deleting.name,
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
    container.read(basesListProvider);
    await container.read(lastAccessedBaseProvider.future);
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('delete-base-confirm')));
    await tester.pumpAndSettle();
  }

  testWidgets('deleting the selected base clears it and does not pick another',
      (tester) async {
    final container = await openDialog(
      tester,
      deleting: school,
      listed: [family, school],
      selected: school,
    );

    await confirm(tester);

    expect(find.byType(DeleteBaseDialog), findsNothing);
    expect(container.read(selectedBaseProvider), isNull);
    expect(container.read(effectiveSelectedBaseProvider), isNull);
    verify(() => bases.clearLastAccessedBase(userId: 'me'.uid)).called(1);
    verifyNever(() => bases.setLastAccessedBase(
          userId: any(named: 'userId'),
          baseId: any(named: 'baseId'),
        ));
  });

  testWidgets('deleting the last-accessed fallback clears it too',
      (tester) async {
    final container = await openDialog(
      tester,
      deleting: school,
      listed: [family, school],
      lastAccessed: school,
    );

    await confirm(tester);

    expect(container.read(selectedBaseProvider), isNull);
    expect(container.read(effectiveSelectedBaseProvider), isNull);
    verify(() => bases.clearLastAccessedBase(userId: 'me'.uid)).called(1);
  });

  testWidgets('deleting a different base leaves the selection', (tester) async {
    final container = await openDialog(
      tester,
      deleting: family,
      listed: [family, school],
      selected: school,
    );

    await confirm(tester);

    expect(container.read(selectedBaseProvider), school);
    verifyNever(() => bases.clearLastAccessedBase(
          userId: any(named: 'userId'),
        ));
  });

  testWidgets('deleting the last base leaves no selection', (tester) async {
    final container = await openDialog(
      tester,
      deleting: school,
      listed: [school],
      selected: school,
    );

    await confirm(tester);

    expect(container.read(selectedBaseProvider), isNull);
    expect(container.read(lastAccessedPublishedProvider)?.base, isNull);
  });

  testWidgets('a failed delete restores the selection and last-accessed',
      (tester) async {
    when(() => bases.deleteBase(
              baseId: any(named: 'baseId'),
              requesterUserId: any(named: 'requesterUserId'),
            ))
        .thenAnswer((_) async => const Left(CacheFailure('Local data error')));
    final container = await openDialog(
      tester,
      deleting: school,
      listed: [family, school],
      lastAccessed: school,
    );

    await confirm(tester);

    expect(find.byType(DeleteBaseDialog), findsOneWidget);
    expect(container.read(selectedBaseProvider), isNull);
    expect(container.read(effectiveSelectedBaseProvider), school);
    verify(() => bases.setLastAccessedBase(
          userId: 'me'.uid,
          baseId: school.id,
        )).called(1);
  });

  testWidgets('offline delete stays in the dialog and does not delete',
      (tester) async {
    when(() => bases.confirmServerReachable(baseId: any(named: 'baseId')))
        .thenAnswer((_) async => const Left(NetworkFailure('unavailable')));
    final container = await openDialog(
      tester,
      deleting: school,
      listed: [family, school],
      selected: school,
    );

    await confirm(tester);

    expect(find.byType(DeleteBaseDialog), findsOneWidget);
    expect(find.text(DeleteBaseDialog.needsConnectionCopy), findsOneWidget);
    expect(container.read(selectedBaseProvider), school);
    verifyNever(() => bases.deleteBase(
          baseId: any(named: 'baseId'),
          requesterUserId: any(named: 'requesterUserId'),
        ));
    verifyNever(
        () => bases.clearLastAccessedBase(userId: any(named: 'userId')));
  });
}
