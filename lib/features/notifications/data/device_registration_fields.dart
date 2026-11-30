import 'package:cloud_firestore/cloud_firestore.dart';

/// The `users/{uid}/devices/{deviceId}` document.
Map<String, Object?> deviceRegistrationFields({
  required String platform,
  required String token,
}) {
  return <String, Object?>{
    'platform': platform,
    'fcmToken': token,
    'updatedAt': FieldValue.serverTimestamp(),
    'schemaVersion': 1,
  };
}
