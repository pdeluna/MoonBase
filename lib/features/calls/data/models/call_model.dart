import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';

/// Persistence DTO for `bases/{baseId}/calls/{callId}`.
///
/// The client only reads these docs. Wire fields used here are `status`,
/// `createdBy`, `createdAt`, and `endedAt`. `roomName`, `endedReason`, and
/// `schemaVersion` stay on the document; they are not part of [Call].
class CallModel {
  const CallModel({
    required this.id,
    required this.baseId,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    this.endedAt,
  });

  /// Firestore doc → model.
  ///
  /// Missing or non-[Timestamp] `createdAt` becomes [DateTime.now] (UTC), the
  /// same stand-in a pending calendar timestamp uses, so a bad value cannot
  /// throw. `endedAt` stays null in that case.
  ///
  /// A missing or non-[String] `createdBy` is stored as `''`. That doc is
  /// unreadable: [isReadable] is false, and [toEntity] must not be called.
  factory CallModel.fromFirestore(
    String id,
    String baseId,
    Map<String, dynamic> data,
  ) {
    final createdBy = data['createdBy'];
    return CallModel(
      id: id,
      baseId: baseId,
      status: CallStatus.parse(data['status']),
      createdBy: createdBy is String ? createdBy : '',
      createdAt: _instant(data['createdAt']) ?? DateTime.now().toUtc(),
      endedAt: _instant(data['endedAt']),
    );
  }

  final String id;
  final String baseId;
  final CallStatus status;
  final String createdBy;
  final DateTime createdAt;
  final DateTime? endedAt;

  /// False when [createdBy] is missing or empty. [UserId] rejects that id.
  bool get isReadable => createdBy.isNotEmpty;

  /// Domain call. Throws [StateError] when [isReadable] is false so an empty
  /// creator never reaches [UserId]'s assert.
  Call toEntity() {
    if (!isReadable) {
      throw StateError('Call doc $id has no createdBy');
    }
    return Call(
      id: id.cid,
      scope: CallScope.base(baseId.bid),
      status: status,
      createdBy: createdBy.uid,
      createdAt: createdAt,
      endedAt: endedAt,
    );
  }
}

DateTime? _instant(Object? raw) => switch (raw) {
      Timestamp ts => ts.toDate().toUtc(),
      DateTime dt => dt.toUtc(),
      _ => null,
    };
