import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:moonbase_skeleton/features/notifications/data/device_registration_fields.dart';
import 'package:moonbase_skeleton/features/notifications/data/device_registration_store.dart';

class FirestoreDeviceRegistrationStore implements DeviceRegistrationStore {
  FirestoreDeviceRegistrationStore({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Future<void> write({
    required String uid,
    required String deviceId,
    required String token,
    required String platform,
  }) {
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .doc(deviceId)
        .set(deviceRegistrationFields(platform: platform, token: token));
  }

  @override
  Future<void> delete({
    required String uid,
    required String deviceId,
  }) {
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .doc(deviceId)
        .delete();
  }
}
