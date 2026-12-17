import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/legacy/screens/signup_screen.dart';

import '../../test_utils/mocks_auth.dart';

Future<MockAuthRepository> _pumpSignUp(WidgetTester tester) async {
  final repo = MockAuthRepository();
  when(repo.getCurrentUser)
      .thenAnswer((_) async => const Right<Failure, User?>(null));
  when(() => repo.signUp(
        email: any(named: 'email'),
        password: any(named: 'password'),
        nickname: any(named: 'nickname'),
      )).thenAnswer((_) async => const Left<Failure, User>(
        ValidationFailure('taken'),
      ));

  await tester.pumpWidget(ProviderScope(
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
    child: const MaterialApp(home: SignUpScreen()),
  ));
  await tester.pump();
  return repo;
}

TextField _password(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).at(2));

void main() {
  testWidgets('password starts hidden and the eye shows then hides it',
      (tester) async {
    await _pumpSignUp(tester);

    expect(_password(tester).obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(_password(tester).obscureText, isFalse);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(_password(tester).obscureText, isTrue);
  });

  testWidgets(
      'the eye does not create an account, and Create account still sends the typed password',
      (tester) async {
    final repo = await _pumpSignUp(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Ada');
    await tester.enterText(find.byType(TextField).at(1), 'ada@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'secret-pw');
    await tester.pump();

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    verifyNever(() => repo.signUp(
          email: any(named: 'email'),
          password: any(named: 'password'),
          nickname: any(named: 'nickname'),
        ));

    await tester.tap(find.widgetWithText(OutlinedButton, 'Create account'));
    await tester.pump();
    await tester.pump();
    verify(() => repo.signUp(
          email: 'ada@example.com',
          password: 'secret-pw',
          nickname: 'Ada',
        )).called(1);
  });
}
