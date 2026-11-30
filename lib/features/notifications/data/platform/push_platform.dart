import 'package:flutter/foundation.dart';

/// Which devices register for push. Tests pass [PushPlatform.android].
enum PushPlatform {
  android,
  ios,
  other;

  static PushPlatform get current {
    if (kIsWeb) return PushPlatform.other;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => PushPlatform.android,
      TargetPlatform.iOS => PushPlatform.ios,
      _ => PushPlatform.other,
    };
  }
}
