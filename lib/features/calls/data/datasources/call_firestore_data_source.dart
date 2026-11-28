import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:moonbase_skeleton/features/calls/data/models/call_model.dart';
import 'package:moonbase_skeleton/features/calls/data/models/live_call_batch.dart';

/// Live-call query for one base. Throws; the repository maps errors.
abstract class CallWatchDataSource {
  Stream<LiveCallBatch> watchLiveCall(String baseId);
}

/// `bases/{baseId}/calls` where `status == live`, capped at one doc.
///
/// `limit(1)` has no `orderBy`: the server keeps a single live call, so no
/// composite index is required. `snapshots(includeMetadataChanges: true)`
/// makes the cache → server transition observable (same as calendar, R5).
class CallFirestoreDataSource implements CallWatchDataSource {
  CallFirestoreDataSource({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _calls(String baseId) =>
      _db.collection('bases').doc(baseId).collection('calls');

  @override
  Stream<LiveCallBatch> watchLiveCall(String baseId) {
    return _calls(baseId)
        .where('status', isEqualTo: 'live')
        .limit(1)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final docs = snap.docs;
      final CallModel? call;
      if (docs.isEmpty) {
        call = null;
      } else {
        final doc = docs.first;
        call = readCallDoc(id: doc.id, baseId: baseId, data: doc.data());
      }
      return LiveCallBatch(
        call: call,
        fromCache: snap.metadata.isFromCache,
      );
    });
  }
}

/// One call doc, or null when it has no creator.
///
/// A missing, non-String, or empty `createdBy` cannot become a user id.
/// The doc is dropped and its id is debug-printed. The snapshot then has no
/// call. Joining still works: `CallController.join()` sends no call id, and
/// the server returns the existing live call.
CallModel? readCallDoc({
  required String id,
  required String baseId,
  required Map<String, dynamic> data,
}) {
  final model = CallModel.fromFirestore(id, baseId, data);
  if (model.isReadable) return model;
  debugPrint('Unreadable call doc $id: missing createdBy');
  return null;
}
