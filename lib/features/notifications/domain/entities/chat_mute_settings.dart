/// Sentinel for "until I turn it back on". Same instant as `CHAT_MUTE_FOREVER`.
final DateTime kChatMuteForever = DateTime.utc(9999, 12, 31);

/// Per-base chat mute for one member. A missing or past [mutedUntil] is off.
class ChatMuteSettings {
  const ChatMuteSettings({this.mutedUntil});

  static const ChatMuteSettings none = ChatMuteSettings();

  /// Server timestamp written by `setChatMute`. Null means not muted.
  final DateTime? mutedUntil;

  bool isActiveAt(DateTime now) {
    final DateTime? until = mutedUntil;
    return until != null && until.isAfter(now);
  }

  /// "Until I turn it back on" — year 9999 sentinel, not a real expiry.
  bool get isForever {
    final DateTime? until = mutedUntil;
    return until != null && !until.isBefore(kChatMuteForever);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatMuteSettings && other.mutedUntil == mutedUntil;

  @override
  int get hashCode => mutedUntil.hashCode;
}

/// Wire values for the `setChatMute` callable.
class ChatMuteChoice {
  const ChatMuteChoice._(this.wire);

  /// Sent as `choice` on the callable (1|2|4|8|"forever"|"off").
  final Object wire;

  static const ChatMuteChoice hour1 = ChatMuteChoice._(1);
  static const ChatMuteChoice hour2 = ChatMuteChoice._(2);
  static const ChatMuteChoice hour4 = ChatMuteChoice._(4);
  static const ChatMuteChoice hour8 = ChatMuteChoice._(8);
  static const ChatMuteChoice forever = ChatMuteChoice._('forever');
  static const ChatMuteChoice off = ChatMuteChoice._('off');
}
