import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = Directory('lib');

  test('only data/media may import livekit_client', () {
    final offenders = <String>[];
    for (final file in lib.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final relative = file.path.replaceAll(r'\', '/');
      final contents = file.readAsStringSync();
      if (!contents.contains('package:livekit_client')) continue;
      if (relative.contains('/features/calls/data/media/')) continue;
      offenders.add(relative);
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('only features/media/data may import video_compress_next', () {
    final offenders = <String>[];
    for (final file in lib.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final relative = file.path.replaceAll(r'\', '/');
      final contents = file.readAsStringSync();
      if (!contents.contains('package:video_compress_next')) continue;
      if (relative.contains('/features/media/data/')) continue;
      offenders.add(relative);
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('presentation must not import firebase_storage_path.dart', () {
    final offenders = <String>[];
    for (final file in lib.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final relative = file.path.replaceAll(r'\', '/');
      if (!relative.contains('/presentation/')) continue;
      final contents = file.readAsStringSync();
      if (contents.contains('firebase_storage_path.dart')) {
        offenders.add(relative);
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test(
    'only livekit_call_video_views.dart may import presentation from data',
    () {
      final offenders = <String>[];
      for (final file in lib.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final relative = file.path.replaceAll(r'\', '/');
        if (!relative.contains('/features/calls/data/')) continue;
        if (relative.endsWith('/data/media/livekit_call_video_views.dart')) {
          continue;
        }
        final contents = file.readAsStringSync();
        if (contents.contains('/presentation/')) {
          offenders.add(relative);
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    },
  );
}
