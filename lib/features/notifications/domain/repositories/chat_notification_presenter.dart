/// Draws and updates stacked chat notifications for one base at a time.
///
/// The live notification is the only unread stack. Implementations must not
/// keep a parallel copy of message lines in SharedPreferences.
abstract class ChatNotificationPresenter {
  /// Shows or appends [preview] from [senderName] for [baseId].
  ///
  /// [recipientUid] is stored in the FLN payload so quick reply can verify
  /// the signed-in account matches the push target.
  Future<void> showMessage({
    required String baseId,
    required String baseName,
    required String senderName,
    required String preview,
    required String recipientUid,
    DateTime? sentAt,
  });

  /// Appends the user's own reply line without a second sound.
  ///
  /// [baseName] is optional; Android reads the live conversation title when
  /// omitted (quick-reply only has the base id in the payload).
  Future<void> appendOwnReply({
    required String baseId,
    required String text,
    String? baseName,
  });

  /// Appends a status line (lock gate, auth mismatch, send failure).
  Future<void> appendStatus({
    required String baseId,
    required String text,
    String? baseName,
  });

  /// Removes the notification for [baseId], if any.
  Future<void> clearBase(String baseId);
}
