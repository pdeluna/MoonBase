import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/member_call_settings.dart';

/// `bases/{baseId}/memberSettings/{uid}` call-alert fields.
///
/// [updatedAt] is the server time. Written with `merge: true` so
/// `chatMutedUntil` (server-only) is left alone. Rules allow these keys
/// on the client write; `callStartedMuted` may be absent on the doc.
Map<String, Object?> memberCallSettingsFields({
  required bool callStartedMuted,
  required String updatedBy,
}) {
  return <String, Object?>{
    'callStartedMuted': callStartedMuted,
    'updatedBy': updatedBy,
    'updatedAt': FieldValue.serverTimestamp(),
    'schemaVersion': 1,
  };
}

/// A missing doc, or any value other than `true`, means alerts are on.
MemberCallSettings memberCallSettingsFromDoc(Map<String, dynamic>? data) {
  if (data == null || data['callStartedMuted'] != true) {
    return MemberCallSettings.notMuted;
  }
  return const MemberCallSettings(callStartedMuted: true);
}
