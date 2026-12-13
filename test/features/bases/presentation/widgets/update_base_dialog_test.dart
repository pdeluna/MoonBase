import 'dart:async';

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
import 'package:moonbase_skeleton/features/bases/presentation/widgets/update_base_dialog.dart';
import '../../../../test_utils/mocks_bases.dart';

Base _family() => Base(
      id: 'family'.bid,
      name: 'Family',
      ownerUserId: 'me'.uid,
      createdAt: DateTime.utc(2026),
    );

void main() {
  setUpAll(registerBasesFallbacks);

  late MockBaseRepository bases;
  var listLoads = 0;

  setUp(() {
    bases = MockBaseRepository();
    listLoads = 0;
    when(() => bases.renameBase(
          baseId: any(named: 'baseId'),
          newName: any(named: 'newName'),
          requesterUserId: any(named: 'requesterUserId'),
        )).thenAnswer((_) async => const Right(null));
  });

  Future<ProviderContainer> openDialog(
    WidgetTester tester, {
    required Base? selected,
    required Base? lastAccessed,
  }) async {
    final family = _family();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          baseRepositoryProvider.overrideWithValue(bases),
          basesListProvider.overrideWith((ref) async {
            listLoads += 1;
            return [family];
          }),
          lastAccessedBaseProvider.overrideWith((ref) async => lastAccessed),
          selectedBaseProvider.overrideWith((ref) => selected),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => UpdateBaseDialog(
                    baseId: family.id.value,
                    currentName: family.name,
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
    await container.read(basesListProvider.future);
    await container.read(lastAccessedBaseProvider.future);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('Save renames once, reloads the list, and updates the selection',
      (tester) async {
    final family = _family();
    final gate = Completer<void>();
    when(() => bases.renameBase(
          baseId: any(named: 'baseId'),
          newName: any(named: 'newName'),
          requesterUserId: any(named: 'requesterUserId'),
        )).thenAnswer((_) async {
      await gate.future;
      return const Right(null);
    });
    final container = await openDialog(
      tester,
      selected: family,
      lastAccessed: null,
    );

    await tester.enterText(find.byType(TextFormField), 'Cabin');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Update Base'), findsOneWidget);

    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    verify(() => bases.renameBase(
          baseId: family.id,
          newName: 'Cabin',
          requesterUserId: 'me'.uid,
        )).called(1);
    await container.read(basesListProvider.future);
    expect(listLoads, 2);
    expect(container.read(selectedBaseProvider)?.name, 'Cabin');
    expect(find.text('Update Base'), findsNothing);
    expect(find.text('Base updated successfully'), findsOneWidget);
  });

  testWidgets('Save updates the name when the base is only last-accessed',
      (tester) async {
    final family = _family();
    final container = await openDialog(
      tester,
      selected: null,
      lastAccessed: family,
    );

    await tester.enterText(find.byType(TextFormField), 'Cabin');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(container.read(selectedBaseProvider)?.name, 'Cabin');
    expect(container.read(selectedBaseProvider)?.id, family.id);
  });

  testWidgets('a failure keeps the dialog open with the error', (tester) async {
    when(() => bases.renameBase(
          baseId: any(named: 'baseId'),
          newName: any(named: 'newName'),
          requesterUserId: any(named: 'requesterUserId'),
        )).thenAnswer((_) async => const Left(NetworkFailure('offline')));
    final family = _family();
    final container = await openDialog(
      tester,
      selected: family,
      lastAccessed: null,
    );

    await tester.enterText(find.byType(TextFormField), 'Cabin');
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(find.text('Update Base'), findsOneWidget);
    expect(find.textContaining('Failed to update base'), findsOneWidget);
    expect(container.read(selectedBaseProvider)?.name, 'Family');
    verify(() => bases.renameBase(
          baseId: any(named: 'baseId'),
          newName: any(named: 'newName'),
          requesterUserId: any(named: 'requesterUserId'),
        )).called(1);
  });
}
