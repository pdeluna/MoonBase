/// What to do with a tapped call notification, given what is loaded.
sealed class CallOpenAction {
  const CallOpenAction();
}

/// Auth or the base list is still loading. Keep the pending base id.
final class CallOpenWait extends CallOpenAction {
  const CallOpenWait();
}

/// Drop the pending base id and leave navigation alone.
final class CallOpenIgnore extends CallOpenAction {
  const CallOpenIgnore();
}

/// Select [baseId], show Chats, and go to `/home` when [goHome] is true.
final class CallOpenSelect extends CallOpenAction {
  const CallOpenSelect({required this.baseId, required this.goHome});

  final String baseId;
  final bool goHome;
}

/// Waits out loading. A settled signed-out user, a failed list, or a base
/// the user is not in opens the app normally. A listed base selects it.
CallOpenAction decideCallOpen({
  required String? pendingBaseId,
  required bool userLoading,
  required bool signedIn,
  required bool basesLoading,
  required bool basesFailed,
  required Iterable<String> baseIds,
  required String currentPath,
}) {
  if (pendingBaseId == null) return const CallOpenWait();
  final String baseId = pendingBaseId.trim();
  if (baseId.isEmpty) return const CallOpenIgnore();
  if (userLoading) return const CallOpenWait();
  if (!signedIn) return const CallOpenIgnore();
  if (basesLoading) return const CallOpenWait();
  if (basesFailed) return const CallOpenIgnore();
  if (!baseIds.contains(baseId)) return const CallOpenIgnore();
  return CallOpenSelect(baseId: baseId, goHome: currentPath != '/home');
}
