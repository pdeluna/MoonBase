import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:moonbase_skeleton/core/error_mapper.dart';

/// Opens [uri] outside MoonBase. Returns false if nothing could open it.
typedef MapsLauncher = Future<bool> Function(Uri uri);

final mapsLauncherProvider = Provider<MapsLauncher>(
  (ref) => (uri) async {
    final opened = await guard(
      () => launchUrl(uri, mode: LaunchMode.externalApplication),
    );
    return opened.getOrElse(() => false);
  },
);
