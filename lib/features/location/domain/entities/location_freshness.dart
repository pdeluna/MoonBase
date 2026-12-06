/// Whether a [LocationFeed] came from the local cache or the server
/// (R5, same posture as `CalendarFreshness`).
enum LocationFreshness {
  /// From the local cache; the server hasn't confirmed it yet.
  cached,

  /// Confirmed by the server.
  live,
}
