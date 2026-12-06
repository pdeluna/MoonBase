/// Newest [max] items, for chat notification MessagingStyle stacking.
List<T> keepLastN<T>(List<T> items, int max) {
  if (max <= 0) return <T>[];
  if (items.length <= max) return List<T>.of(items);
  return items.sublist(items.length - max);
}
