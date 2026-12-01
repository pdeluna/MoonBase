import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';

/// One ring doc, or null when it cannot be shown.
///
/// A missing status, a status other than `ringing`, `accepted`, or
/// `cancelled`, a missing `expiresAt`, or a `ringCount` that is not a
/// non-negative int is dropped. The id is debug-printed. The sheet then
/// treats that person as having no ring doc.
MemberRing? readRingDoc({
  required String id,
  required Map<String, dynamic> data,
}) {
  final status = _status(data['status']);
  final expiresAt = _instant(data['expiresAt']);
  final ringCount = data['ringCount'];
  if (id.isEmpty ||
      status == null ||
      expiresAt == null ||
      ringCount is! int ||
      ringCount < 0) {
    debugPrint('Unreadable ring doc $id');
    return null;
  }
  return MemberRing(
    userId: UserId(id),
    status: status,
    ringCount: ringCount,
    expiresAt: expiresAt,
  );
}

RingStatus? _status(Object? raw) {
  switch (raw) {
    case 'ringing':
      return RingStatus.ringing;
    case 'accepted':
      return RingStatus.accepted;
    case 'cancelled':
      return RingStatus.cancelled;
    default:
      return null;
  }
}

DateTime? _instant(Object? raw) => switch (raw) {
      Timestamp ts => ts.toDate().toUtc(),
      DateTime dt => dt.toUtc(),
      _ => null,
    };
