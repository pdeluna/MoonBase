/// Colours for the incoming-call screen, taken from the theme on screen.
class RingAppearance {
  const RingAppearance({
    required this.mode,
    required this.background,
    required this.primaryText,
    required this.secondaryText,
    required this.track,
    required this.thumb,
    required this.accept,
    required this.decline,
  });

  /// `dark` or `light`.
  final String mode;
  final int background;
  final int primaryText;
  final int secondaryText;
  final int track;
  final int thumb;
  final int accept;
  final int decline;

  @override
  bool operator ==(Object other) {
    return other is RingAppearance &&
        other.mode == mode &&
        other.background == background &&
        other.primaryText == primaryText &&
        other.secondaryText == secondaryText &&
        other.track == track &&
        other.thumb == thumb &&
        other.accept == accept &&
        other.decline == decline;
  }

  @override
  int get hashCode => Object.hash(
        mode,
        background,
        primaryText,
        secondaryText,
        track,
        thumb,
        accept,
        decline,
      );
}
