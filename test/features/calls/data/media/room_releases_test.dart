import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/data/media/room_releases.dart';

void main() {
  const timeout = Duration(milliseconds: 50);

  RoomReleases makeReleases() => RoomReleases(timeout: timeout);

  test('settled completes at once when nothing has run', () async {
    await expectLater(makeReleases().settled, completes);
  });

  test('settled waits for a running release', () async {
    final tracker = makeReleases();
    final gate = Completer<void>();
    var settledDone = false;
    unawaited(tracker.run(() => gate.future));
    unawaited(tracker.settled.then((_) => settledDone = true));

    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(settledDone, isFalse);

    gate.complete();
    await tracker.settled;
    expect(settledDone, isTrue);
  });

  test('a release that never finishes times out without error', () async {
    final tracker = makeReleases();
    await expectLater(
      tracker.run(() => Completer<void>().future),
      completes,
    );
    await expectLater(tracker.settled, completes);
  });

  test('a release that throws asynchronously completes normally', () async {
    final tracker = makeReleases();
    await expectLater(
      tracker.run(() async {
        throw StateError('async');
      }),
      completes,
    );
  });

  test('a release that throws synchronously completes normally', () async {
    final tracker = makeReleases();
    await expectLater(
      tracker.run(() => throw StateError('x')),
      completes,
    );
  });

  test('settled waits for every overlapping release', () async {
    final tracker = makeReleases();
    final a = Completer<void>();
    final b = Completer<void>();
    unawaited(tracker.run(() => a.future));
    unawaited(tracker.run(() => b.future));

    var settledDone = false;
    unawaited(tracker.settled.then((_) => settledDone = true));

    a.complete();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(settledDone, isFalse);

    b.complete();
    await tracker.settled;
    expect(settledDone, isTrue);
  });

  test('run starts the release before it returns', () {
    final tracker = makeReleases();
    var started = false;
    final pending = tracker.run(() async {
      started = true;
      await Completer<void>().future;
    });
    expect(started, isTrue);
    unawaited(pending);
  });
}
