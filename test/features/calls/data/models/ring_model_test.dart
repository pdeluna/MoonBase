import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/models/ring_model.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';

void main() {
  final expiresAt = DateTime.utc(2026, 6, 1, 12, 0, 30);

  Map<String, dynamic> doc({
    Object? status = 'ringing',
    Object? ringCount = 1,
    Object? expiresAtValue,
    bool includeExpiresAt = true,
  }) {
    return <String, dynamic>{
      'ringerUid': 'ada',
      if (status != null) 'status': status,
      'ringCount': ringCount,
      if (includeExpiresAt)
        'expiresAt': expiresAtValue ?? Timestamp.fromDate(expiresAt),
      'schemaVersion': 1,
    };
  }

  test('reads a ringing, accepted, or cancelled doc', () {
    expect(
      readRingDoc(id: 'cara', data: doc()),
      MemberRing(
        userId: const UserId('cara'),
        status: RingStatus.ringing,
        ringCount: 1,
        expiresAt: expiresAt,
      ),
    );
    expect(
      readRingDoc(id: 'cara', data: doc(status: 'accepted', ringCount: 2))
          ?.status,
      RingStatus.accepted,
    );
    expect(
      readRingDoc(id: 'cara', data: doc(status: 'cancelled'))?.status,
      RingStatus.cancelled,
    );
  });

  test('a DateTime expiresAt is accepted', () {
    expect(
      readRingDoc(id: 'cara', data: doc(expiresAtValue: expiresAt))?.expiresAt,
      expiresAt,
    );
  });

  test('an unreadable doc is dropped', () {
    expect(readRingDoc(id: '', data: doc()), isNull);
    expect(readRingDoc(id: 'cara', data: doc(status: 'room_finished')), isNull);
    expect(readRingDoc(id: 'cara', data: doc(status: null)), isNull);
    expect(readRingDoc(id: 'cara', data: doc(includeExpiresAt: false)), isNull);
    expect(readRingDoc(id: 'cara', data: doc(expiresAtValue: 'soon')), isNull);
    expect(readRingDoc(id: 'cara', data: doc(ringCount: -1)), isNull);
    expect(readRingDoc(id: 'cara', data: doc(ringCount: '1')), isNull);
  });
}
