/// Lifecycle of a call doc.
///
/// [unknown] is any value this build does not recognise, so a newer server
/// status cannot crash an older app.
enum CallStatus {
  live,
  ended,
  unknown;

  /// Maps a wire value. Anything other than `live` or `ended` is [unknown].
  static CallStatus parse(Object? raw) {
    if (raw is! String) return CallStatus.unknown;
    for (final status in CallStatus.values) {
      if (status != CallStatus.unknown && status.name == raw) return status;
    }
    return CallStatus.unknown;
  }
}
