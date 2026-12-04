import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/media/call_media_driver.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_call_video_views.dart';
import 'package:moonbase_skeleton/features/calls/presentation/video/call_video_views.dart';

void main() {
  late StreamController<CallMediaDriverEvent> changes;
  late List<({String identity, bool isLocal, CallVideoSource source})> calls;
  late LiveKitCallVideoViews views;

  setUp(() {
    // Match the driver's sync broadcast so a published event rebuilds in
    // the same turn (async broadcast would need an extra microtask wait).
    changes = StreamController<CallMediaDriverEvent>.broadcast(sync: true);
    calls = [];
    views = LiveKitCallVideoViews(
      changes: changes.stream,
      lookup: (
        String identity, {
        required bool isLocal,
        required CallVideoSource source,
      }) {
        calls.add((identity: identity, isLocal: isLocal, source: source));
        return null;
      },
    );
  });

  tearDown(() async {
    await changes.close();
  });

  testWidgets('null lookup shows the placeholder', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: views.participantVideo(
          const UserId('ada'),
          source: CallVideoSource.camera,
          isLocal: true,
          placeholder: const Text('P'),
        ),
      ),
    );

    expect(find.text('P'), findsOneWidget);
    expect(calls, hasLength(1));
    expect(calls.single.identity, 'ada');
    expect(calls.single.isLocal, isTrue);
    expect(calls.single.source, CallVideoSource.camera);
  });

  testWidgets('a driver event re-resolves the track', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: views.participantVideo(
          const UserId('bob'),
          source: CallVideoSource.screen,
          isLocal: false,
          placeholder: const Text('P'),
        ),
      ),
    );
    expect(calls, hasLength(1));

    changes.add(const CallMediaParticipantsChanged());
    await tester.pump();

    expect(calls, hasLength(2));
    expect(calls.last.identity, 'bob');
    expect(calls.last.isLocal, isFalse);
    expect(calls.last.source, CallVideoSource.screen);
  });

  testWidgets('dispose cancels the subscription', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: views.participantVideo(
          const UserId('ada'),
          source: CallVideoSource.camera,
          isLocal: true,
          placeholder: const Text('P'),
        ),
      ),
    );
    expect(calls, hasLength(1));

    await tester.pumpWidget(const SizedBox());
    changes.add(const CallMediaParticipantsChanged());
    await tester.pump();

    expect(calls, hasLength(1));
  });
}
