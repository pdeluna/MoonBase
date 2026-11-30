import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// Someone the media session says is in the room.
@immutable
class CallParticipant {
  const CallParticipant({
    required this.userId,
    required this.displayName,
    required this.isLocal,
    required this.isSpeaking,
    required this.isMuted,
  });

  final UserId userId;
  final String displayName;
  final bool isLocal;
  final bool isSpeaking;
  final bool isMuted;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CallParticipant &&
        other.userId == userId &&
        other.displayName == displayName &&
        other.isLocal == isLocal &&
        other.isSpeaking == isSpeaking &&
        other.isMuted == isMuted;
  }

  @override
  int get hashCode =>
      Object.hash(userId, displayName, isLocal, isSpeaking, isMuted);

  @override
  String toString() => 'CallParticipant(${userId.value}, local: $isLocal)';
}
