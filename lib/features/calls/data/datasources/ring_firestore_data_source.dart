import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:moonbase_skeleton/features/calls/data/models/ring_model.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';

/// Ring docs for one call. Throws; the repository maps the error.
abstract class RingWatchDataSource {
  Stream<List<MemberRing>> watchRings({
    required String baseId,
    required String callId,
  });
}

/// `bases/{baseId}/calls/{callId}/rings`.
///
/// Every doc, not only `status == ringing`: accepted, cancelled, and a
/// ringing doc past `expiresAt` are all rows. `includeMetadataChanges` makes
/// the cache → server transition observable, same as the live-call query.
class RingFirestoreDataSource implements RingWatchDataSource {
  RingFirestoreDataSource({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<List<MemberRing>> watchRings({
    required String baseId,
    required String callId,
  }) {
    return _db
        .collection('bases')
        .doc(baseId)
        .collection('calls')
        .doc(callId)
        .collection('rings')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final rings = <MemberRing>[];
      for (final doc in snap.docs) {
        final ring = readRingDoc(id: doc.id, data: doc.data());
        if (ring != null) rings.add(ring);
      }
      return rings;
    });
  }
}
