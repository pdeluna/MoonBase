import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';

/// A call doc the client can read. Membership lives in the media session,
/// not on this object.
class Call {
  const Call({
    required this.id,
    required this.scope,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    this.endedAt,
  });

  final CallId id;
  final CallScope scope;
  final CallStatus status;
  final UserId createdBy;
  final DateTime createdAt;
  final DateTime? endedAt;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Call &&
        other.id == id &&
        other.scope == scope &&
        other.status == status &&
        other.createdBy == createdBy &&
        other.createdAt == createdAt &&
        other.endedAt == endedAt;
  }

  @override
  int get hashCode =>
      Object.hash(id, scope, status, createdBy, createdAt, endedAt);

  @override
  String toString() => 'Call(${id.value}, ${status.name})';
}
