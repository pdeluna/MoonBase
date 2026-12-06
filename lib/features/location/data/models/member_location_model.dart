import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

/// Codec for `bases/{baseId}/locations/{uid}`. The doc id is the uid.
///
/// Writes match `isValidLocationWrite` in firestore.rules exactly: six keys,
/// `capturedAt` from the phone, `updatedAt` from the server.
class MemberLocationModel {
  const MemberLocationModel._();

  static const firestoreSchemaVersion = 1;

  /// Null for a doc this build can't read (another schema version, a missing
  /// or mistyped field). The feed skips it instead of failing.
  static MemberLocation? fromFirestore(String uid, Map<String, dynamic> data) {
    if (uid.isEmpty) return null;
    if (data['schemaVersion'] != firestoreSchemaVersion) return null;
    final lat = _double(data['lat']);
    final lng = _double(data['lng']);
    final accuracyM = _double(data['accuracyM']);
    final capturedAt = data['capturedAt'];
    if (lat == null ||
        lng == null ||
        accuracyM == null ||
        capturedAt is! Timestamp) {
      return null;
    }
    return MemberLocation(
      uid: UserId(uid),
      lat: lat,
      lng: lng,
      accuracyM: accuracyM,
      capturedAt: capturedAt.toDate().toUtc(),
    );
  }

  static Map<String, dynamic> toFirestore(DeviceFix fix) => <String, dynamic>{
        'lat': fix.lat,
        'lng': fix.lng,
        'accuracyM': fix.accuracyM,
        'capturedAt': Timestamp.fromDate(fix.capturedAt.toUtc()),
        'updatedAt': FieldValue.serverTimestamp(),
        'schemaVersion': firestoreSchemaVersion,
      };
}

double? _double(Object? raw) => switch (raw) {
      num n => n.toDouble(),
      _ => null,
    };
