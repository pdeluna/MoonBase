import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/member_call_settings_data_source.dart';

class MemberCallSettingsFirestoreDataSource
    implements MemberCallSettingsDataSource {
  MemberCallSettingsFirestoreDataSource({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String baseId, String uid) {
    return _firestore
        .collection('bases')
        .doc(baseId)
        .collection('memberSettings')
        .doc(uid);
  }

  @override
  Stream<Map<String, dynamic>?> watch({
    required String baseId,
    required String uid,
  }) {
    return _doc(baseId, uid).snapshots().map((snapshot) => snapshot.data());
  }

  @override
  Future<void> set({
    required String baseId,
    required String uid,
    required Map<String, Object?> data,
  }) {
    // merge: true so call-alert writes do not clear chatMutedUntil.
    return _doc(baseId, uid).set(data, SetOptions(merge: true));
  }
}
