/// Draws and updates stacked chat notifications for one base at a time.
///
/// The live notification is the only unread stack. Implementations must not
/// keep a parallel copy of message lines in SharedPreferences.
abstract class ChatNotificationPresenter {
  /// Shows or appends [preview] from [senderName] for [baseId].
  Future<void> showMessage({
    required String baseId,
    required String baseName,
    required String senderName,
    required String preview,
    DateTime? sentAt,
  });

  /// Appends the user's own reply line without a second sound.
  Future<void> appendOwnReply({
    required String baseId,
    required String baseName,
    required String text,
  });

  /// Appends a status line (lock gate, auth mismatch, send failure).
  Future<void> appendStatus({
    required String baseId,
    required String baseName,
    required String text,
  });

  /// Removes the notification for [baseId], if any.
  Future<void> clearBase(String baseId);
}
