import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/presentation/locked_call_redirect.dart';

void main() {
  const LockedCall claim = LockedCall(baseId: 'base-a', callId: 'call-1');

  test('no claim defers', () {
    var dismissed = false;
    expect(
      lockedCallRedirect(
        claim: null,
        requestedPath: '/home',
        currentPath: '/call/base-a',
        onRequestDismiss: () => dismissed = true,
      ),
      isNull,
    );
    expect(dismissed, isFalse);
  });

  test('the claimed call path and splash are allowed', () {
    var dismissed = false;
    expect(
      lockedCallRedirect(
        claim: claim,
        requestedPath: '/call/base-a',
        currentPath: '/splash',
        onRequestDismiss: () => dismissed = true,
      ),
      isNull,
    );
    expect(
      lockedCallRedirect(
        claim: claim,
        requestedPath: '/splash',
        currentPath: '/call/base-a',
        onRequestDismiss: () => dismissed = true,
      ),
      isNull,
    );
    expect(dismissed, isFalse);
  });

  test('anything else returns the call path', () {
    var dismissed = false;
    expect(
      lockedCallRedirect(
        claim: claim,
        requestedPath: '/home',
        currentPath: '/splash',
        onRequestDismiss: () => dismissed = true,
      ),
      '/call/base-a',
    );
    expect(dismissed, isFalse);
  });

  test('already on the call path also requests dismiss', () {
    var dismissed = false;
    expect(
      lockedCallRedirect(
        claim: claim,
        requestedPath: '/profile',
        currentPath: '/call/base-a',
        onRequestDismiss: () => dismissed = true,
      ),
      '/call/base-a',
    );
    expect(dismissed, isTrue);
  });
}
