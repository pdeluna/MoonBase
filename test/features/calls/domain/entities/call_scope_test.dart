import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';

void main() {
  test('two base scopes with the same id are equal', () {
    final a = CallScope.base('base1'.bid);
    final b = CallScope.base(const BaseId('base1'));

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.type, CallScopeType.base);
    expect(a.id, 'base1');
  });

  test('base scopes with different ids are not equal', () {
    expect(
      CallScope.base('base1'.bid),
      isNot(equals(CallScope.base('base2'.bid))),
    );
  });
}
