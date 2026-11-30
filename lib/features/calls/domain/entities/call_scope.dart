import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// Which kind of place a call belongs to.
///
/// Only [base] ships in this slice. A later scope (for example a
/// conversation) is another value here, not a new id type.
enum CallScopeType { base }

/// One scope: a [type] plus the id of that place.
@immutable
class CallScope {
  const CallScope._(this.type, this.id) : assert(id != '');

  factory CallScope.base(BaseId id) =>
      CallScope._(CallScopeType.base, id.value);

  final CallScopeType type;
  final String id;

  @override
  bool operator ==(Object other) =>
      other is CallScope && other.type == type && other.id == id;

  @override
  int get hashCode => Object.hash(type, id);

  @override
  String toString() => 'CallScope(${type.name}:$id)';
}
