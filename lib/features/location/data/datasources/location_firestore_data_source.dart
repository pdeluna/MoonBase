import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/data/datasources/location_data_source.dart';
import 'package:moonbase_skeleton/features/location/data/models/member_location_model.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

/// Cloud Firestore `bases/{baseId}/locations/{uid}`.
///
/// The whole collection is watched with `includeMetadataChanges: true` so
/// the cache-to-live change is visible (R5). It holds one small doc per
/// sharing member, so there's no query, order or index. Unreadable docs are
/// skipped (see [MemberLocationModel.fromFirestore]).
class LocationFirestoreDataSource implements LocationDataSource {
  LocationFirestoreDataSource({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _col(String baseId) =>
      _db.collection('bases').doc(baseId).collection('locations');

  @override
  Stream<LocationBatch> watchLocations({required String baseId}) =>
      _col(baseId).snapshots(includeMetadataChanges: true).map((snap) {
        final locations = <MemberLocation>[];
        for (final d in snap.docs) {
          final location = MemberLocationModel.fromFirestore(d.id, d.data());
          if (location != null) locations.add(location);
        }
        return LocationBatch(
          locations: locations,
          fromCache: snap.metadata.isFromCache,
        );
      });

  @override
  Future<void> setLocation({
    required String baseId,
    required String uid,
    required DeviceFix fix,
    DateTime? liveUntil,
  }) =>
      _col(baseId).doc(uid).set(
            MemberLocationModel.toFirestore(fix, liveUntil: liveUntil),
          );

  @override
  Future<void> clearLiveUntil({
    required String baseId,
    required String uid,
  }) =>
      _col(baseId).doc(uid).update(<String, dynamic>{
        'liveUntil': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> deleteLocation({required String baseId, required String uid}) =>
      _col(baseId).doc(uid).delete();

  CollectionReference<Map<String, dynamic>> _requests(String baseId) =>
      _db.collection('bases').doc(baseId).collection('locationRequests');

  @override
  Future<void> setLocationRequest({
    required String baseId,
    required String uid,
  }) =>
      _requests(baseId).doc(uid).set(<String, dynamic>{
        'requestedAt': FieldValue.serverTimestamp(),
        'schemaVersion': MemberLocationModel.firestoreSchemaVersion,
      });

  @override
  Stream<List<LocationRequest>> watchLocationRequests({
    required String baseId,
  }) =>
      _requests(baseId).snapshots().map((snap) {
        final requests = <LocationRequest>[];
        for (final doc in snap.docs) {
          final request = locationRequestFromFirestore(doc.id, doc.data());
          if (request != null) requests.add(request);
        }
        return requests;
      });
}

/// Null until `requestedAt` is a timestamp. A local write's server timestamp
/// is null until the server fills it in.
LocationRequest? locationRequestFromFirestore(
  String uid,
  Map<String, dynamic> data,
) {
  if (uid.isEmpty) return null;
  if (data['schemaVersion'] != MemberLocationModel.firestoreSchemaVersion) {
    return null;
  }
  final requestedAt = data['requestedAt'];
  if (requestedAt is! Timestamp) return null;
  return LocationRequest(
    requesterUid: UserId(uid),
    requestedAt: requestedAt.toDate().toUtc(),
  );
}
