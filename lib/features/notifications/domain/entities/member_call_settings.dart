/// This member's call-alert choices for one base.
///
/// A missing settings doc is [notMuted].
class MemberCallSettings {
  const MemberCallSettings({required this.callStartedMuted});

  /// Alerts for a call starting in this base are off.
  final bool callStartedMuted;

  static const MemberCallSettings notMuted =
      MemberCallSettings(callStartedMuted: false);
}
