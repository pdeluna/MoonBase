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
import 'package:moonbase_skeleton/features/bases/presentation/widgets/create_base_dialog.dart';
import 'package:moonbase_skeleton/features/bases/presentation/widgets/join_base_dialog.dart';
import '../../../../test_utils/mocks_bases.dart';

Base _base(String id, String name) => Base(
      id: id.bid,
      name: name,
      ownerUserId: 'me'.uid,
      createdAt: DateTime.utc(2026),
    );

void main() {
  setUpAll(registerBasesFallbacks);

  late MockBaseRepository bases;

  setUp(() {
    bases = MockBaseRepository();
    when(() => bases.setLastAccessedBase(
          userId: any(named: 'userId'),
          baseId: any(named: 'baseId'),
        )).thenAnswer((_) async => const Right(null));
  });

  Future<void> pump(
    WidgetTester tester,
    Widget dialog,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          baseRepositoryProvider.overrideWithValue(bases),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => dialog,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('creating the same name twice writes two bases', (tester) async {
    var n = 0;
    when(() => bases.createBase(
          name: any(named: 'name'),
          ownerUserId: any(named: 'ownerUserId'),
        )).thenAnswer((_) async {
      n += 1;
      return Right(_base('b$n', 'Home'));
    });
    await pump(tester, const CreateBaseDialog());

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Home');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
    }

    verify(() => bases.createBase(
          name: 'Home',
          ownerUserId: 'me'.uid,
        )).called(2);
    expect(n, 2);
  });

  testWidgets('joining the same code again joins again', (tester) async {
    var n = 0;
    when(() => bases.joinBase(
          inviteCode: any(named: 'inviteCode'),
          userId: any(named: 'userId'),
        )).thenAnswer((_) async {
      n += 1;
      return Right(_base('b$n', 'Home'));
    });
    await pump(tester, const JoinBaseDialog());

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'ABC234');
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
    }

    verify(() => bases.joinBase(
          inviteCode: 'ABC234',
          userId: 'me'.uid,
        )).called(2);
  });

  testWidgets('a failed create retries the use case', (tester) async {
    var calls = 0;
    when(() => bases.createBase(
          name: any(named: 'name'),
          ownerUserId: any(named: 'ownerUserId'),
        )).thenAnswer((_) async {
      calls += 1;
      if (calls == 1) return const Left(UnknownFailure('nope'));
      return Right(_base('b2', 'Home'));
    });
    await pump(tester, const CreateBaseDialog());

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Home');
    await tester.tap(find.text('Create'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Failed to create base'), findsOneWidget);

    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    verify(() => bases.createBase(
          name: 'Home',
          ownerUserId: 'me'.uid,
        )).called(2);
  });
}
