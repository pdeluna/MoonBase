import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/models/call_model.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';

void main() {
  final createdAt = DateTime.utc(2026, 1, 2, 3, 4, 5);
  final endedAt = DateTime.utc(2026, 1, 2, 4);

  Map<String, dynamic> doc({
    Object? status = 'live',
    Object? createdBy = 'u1',
    Object? createdAtValue,
    Object? endedAtValue,
    bool includeCreatedBy = true,
    bool includeCreatedAt = true,
    bool includeEndedAt = false,
  }) {
    return <String, dynamic>{
      'status': status,
      if (includeCreatedBy) 'createdBy': createdBy,
      'roomName': 'base:b1:c1',
      'schemaVersion': 1,
      if (includeCreatedAt)
        'createdAt': createdAtValue ?? Timestamp.fromDate(createdAt),
      if (includeEndedAt) 'endedAt': endedAtValue,
    };
  }

  CallModel read(Map<String, dynamic> data) =>
      CallModel.fromFirestore('c1', 'b1', data);

  group('CallModel', () {
    test('live, ended, and unknown status', () {
      expect(read(doc()).status, CallStatus.live);
      expect(read(doc(status: 'ended')).status, CallStatus.ended);
      expect(read(doc(status: 'paused')).status, CallStatus.unknown);
      expect(read(doc(status: 3)).status, CallStatus.unknown);
      expect(read(doc(status: null)).status, CallStatus.unknown);
    });

    test('missing or non-Timestamp createdAt uses a UTC now stand-in', () {
      final before = DateTime.now().toUtc();
      final missing = read(doc(includeCreatedAt: false));
      final notATimestamp = read(doc(createdAtValue: 'yesterday'));
      final after = DateTime.now().toUtc();

      expect(missing.createdAt.isBefore(before), isFalse);
      expect(missing.createdAt.isAfter(after), isFalse);
      expect(missing.createdAt.isUtc, isTrue);
      expect(notATimestamp.createdAt.isBefore(before), isFalse);
      expect(notATimestamp.createdAt.isAfter(after), isFalse);
    });

    test('endedAt is null when absent and a UTC instant when set', () {
      final open = read(doc());
      expect(open.endedAt, isNull);

      final closed = read(doc(
        status: 'ended',
        includeEndedAt: true,
        endedAtValue: Timestamp.fromDate(endedAt),
      ));
      expect(closed.endedAt, endedAt);
      expect(closed.endedAt!.isUtc, isTrue);

      final badEndedAt = read(doc(
        includeEndedAt: true,
        endedAtValue: 'later',
      ));
      expect(badEndedAt.endedAt, isNull);
    });

    test(
        'toEntity maps a readable doc and skips wire fields Call does not have',
        () {
      final entity = read(doc(
        status: 'ended',
        includeEndedAt: true,
        endedAtValue: Timestamp.fromDate(endedAt),
      )).toEntity();

      expect(
        entity,
        Call(
          id: 'c1'.cid,
          scope: CallScope.base('b1'.bid),
          status: CallStatus.ended,
          createdBy: 'u1'.uid,
          createdAt: createdAt,
          endedAt: endedAt,
        ),
      );
    });

    test('empty createdBy never reaches the UserId assert', () {
      final missing = read(doc(includeCreatedBy: false));
      final empty = read(doc(createdBy: ''));
      final notAString = read(doc(createdBy: 7));

      expect(missing.isReadable, isFalse);
      expect(empty.isReadable, isFalse);
      expect(notAString.isReadable, isFalse);
      expect(missing.toEntity, throwsStateError);
      expect(empty.toEntity, throwsStateError);
      expect(notAString.toEntity, throwsStateError);
    });
  });
}
