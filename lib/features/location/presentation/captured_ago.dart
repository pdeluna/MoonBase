/// "x ago" for a location's `capturedAt`. A reading from slightly in the
/// future (phone clocks drift) reads as "just now".
String capturedAgo(DateTime capturedAt, {required DateTime now}) {
  final age = now.toUtc().difference(capturedAt.toUtc());
  if (age < const Duration(minutes: 1)) return 'just now';
  if (age < const Duration(hours: 1)) return '${age.inMinutes} min ago';
  if (age < const Duration(hours: 24)) return '${age.inHours} h ago';
  if (age < const Duration(hours: 48)) return 'yesterday';
  return '${age.inDays} days ago';
}
