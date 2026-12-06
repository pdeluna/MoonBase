import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';

/// Reads `chatMutedUntil` from `bases/{baseId}/memberSettings/{uid}`.
ChatMuteSettings chatMuteSettingsFromDoc(Map<String, dynamic>? data) {
  if (data == null) return ChatMuteSettings.none;
  final Object? raw = data['chatMutedUntil'];
  if (raw is Timestamp) {
    return ChatMuteSettings(mutedUntil: raw.toDate());
  }
  if (raw is DateTime) {
    return ChatMuteSettings(mutedUntil: raw);
  }
  return ChatMuteSettings.none;
}
