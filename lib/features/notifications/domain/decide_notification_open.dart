/// What to do with a tapped notification, given what is loaded.
sealed class NotificationOpenAction {
  const NotificationOpenAction();
}

/// Auth or the base list is still loading. Keep the pending base id.
final class NotificationOpenWait extends NotificationOpenAction {
  const NotificationOpenWait();
}

/// Drop the pending base id and leave navigation alone.
final class NotificationOpenIgnore extends NotificationOpenAction {
  const NotificationOpenIgnore();
}

/// Select [baseId], show Chats, and go to `/home` when [goHome] is true.
final class NotificationOpenSelect extends NotificationOpenAction {
  const NotificationOpenSelect({required this.baseId, required this.goHome});

  final String baseId;
  final bool goHome;
}

/// Waits out loading. A settled signed-out user, a failed list, or a base
/// the user is not in opens the app normally. A listed base selects it.
NotificationOpenAction decideNotificationOpen({
  required String? pendingBaseId,
  required bool userLoading,
  required bool signedIn,
  required bool basesLoading,
  required bool basesFailed,
  required Iterable<String> baseIds,
  required String currentPath,
}) {
  if (pendingBaseId == null) return const NotificationOpenWait();
  final String baseId = pendingBaseId.trim();
  if (baseId.isEmpty) return const NotificationOpenIgnore();
  if (userLoading) return const NotificationOpenWait();
  if (!signedIn) return const NotificationOpenIgnore();
  if (basesLoading) return const NotificationOpenWait();
  if (basesFailed) return const NotificationOpenIgnore();
  if (!baseIds.contains(baseId)) return const NotificationOpenIgnore();
  return NotificationOpenSelect(baseId: baseId, goHome: currentPath != '/home');
}
