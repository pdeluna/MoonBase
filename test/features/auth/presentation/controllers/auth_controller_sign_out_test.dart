import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/domain/repositories/auth_repository.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/get_current_user.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/sign_in.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/sign_out.dart';
import 'package:moonbase_skeleton/features/auth/domain/usecases/sign_up.dart';
import 'package:moonbase_skeleton/features/auth/presentation/controllers/auth_controller.dart';

void main() {
  test('a before-sign-out hook is abandoned after 5 seconds', () {
    fakeAsync((async) {
      final repo = _Repo();
      final hung = Completer<void>();
      final controller = AuthController(
        GetCurrentUser(repo),
        SignUp(repo),
        SignIn(repo),
        SignOut(repo),
        beforeSignOut: [() => hung.future],
      );

      var done = false;
      unawaited(controller.signOut().then((_) => done = true));

      async.elapse(const Duration(seconds: 4));
      expect(repo.signOuts, 0);
      expect(done, isFalse);

      async.elapse(const Duration(seconds: 1));
      async.flushMicrotasks();
      expect(repo.signOuts, 1);
      expect(done, isTrue);
    });
  });

  test('a throwing before-sign-out hook still reaches sign-out', () {
    fakeAsync((async) {
      final repo = _Repo();
      final controller = AuthController(
        GetCurrentUser(repo),
        SignUp(repo),
        SignIn(repo),
        SignOut(repo),
        beforeSignOut: [
          () async => throw StateError('offline'),
        ],
      );

      var done = false;
      unawaited(controller.signOut().then((_) => done = true));
      async.flushMicrotasks();

      expect(repo.signOuts, 1);
      expect(done, isTrue);
    });
  });
}

class _Repo implements AuthRepository {
  var signOuts = 0;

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
  Future<Either<Failure, void>> signOut() async {
    signOuts += 1;
    return const Right(null);
  }

  @override
  Future<Either<Failure, User?>> getCurrentUser() {
    throw UnimplementedError();
  }
}
