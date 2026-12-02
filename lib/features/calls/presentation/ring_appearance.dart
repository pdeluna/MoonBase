import 'package:flutter/material.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';

/// The incoming-call screen paints these fields and no others.
///
/// [mode] follows the theme controller: dark stays dark, and every other
/// [ThemeMode] is light. The colour values are the theme that is on screen,
/// not a second copy of the palette.
RingAppearance ringAppearanceFrom(ThemeData theme, ThemeMode mode) {
  final ColorScheme scheme = theme.colorScheme;
  return RingAppearance(
    mode: mode == ThemeMode.dark ? 'dark' : 'light',
    background: theme.scaffoldBackgroundColor.toARGB32(),
    primaryText: scheme.onSurface.toARGB32(),
    secondaryText: scheme.onSurfaceVariant.toARGB32(),
    track: scheme.surfaceContainerHighest.toARGB32(),
    thumb: scheme.surface.toARGB32(),
    accept: scheme.primary.toARGB32(),
    decline: scheme.error.toARGB32(),
  );
}
