import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';

void main() {
  const Map<String, String> ring = <String, String>{
    'type': 'ring',
    'baseId': 'base1',
    'callId': 'call1',
    'callerName': 'Ada',
    'baseName': 'Family',
    'expiresAt': '1700000030000',
  };

  group('parseRingPush', () {
    test('rejects a ring or cancel missing baseId, callId, or expiresAt', () {
      expect(parseRingPush(<String, String>{...ring, 'baseId': ''}), isNull);
      expect(parseRingPush(<String, String>{...ring, 'baseId': '  '}), isNull);
      expect(
        parseRingPush(<String, String>{...ring}..remove('callId')),
        isNull,
      );
      expect(
        parseRingPush(<String, String>{...ring, 'expiresAt': 'soon'}),
        isNull,
      );
      expect(
        parseRingPush(<String, String>{...ring}..remove('expiresAt')),
        isNull,
      );

      final Map<String, String> cancel = <String, String>{
        'type': 'ring_cancel',
        'baseId': 'base1',
        'callId': 'call1',
        'expiresAt': '1700000030000',
      };
      expect(parseRingPush(<String, String>{...cancel}..remove('baseId')), isNull);
      expect(parseRingPush(cancel), isA<ParsedRingCancel>());
      expect(parseRingPush(<String, String>{'type': 'call_started'}), isNull);
    });

    test('a blank name is shown as MoonBase', () {
      final ParsedRingPush? parsed = parseRingPush(<String, String>{
        ...ring,
        'callerName': '  ',
        'baseName': '',
      });
      expect(parsed, isA<ParsedRing>());
      final RingPayload payload = (parsed! as ParsedRing).ring;
      expect(payload.title, 'MoonBase is calling');
      expect(payload.body, 'MoonBase');
      expect(payload.displayCallerName, 'MoonBase');
    });
  });

  group('shouldShowRing', () {
    test('an expiresAt that is now or earlier is not shown', () {
      final RingPayload payload = (parseRingPush(ring)! as ParsedRing).ring;
      expect(
        shouldShowRing(
          payload,
          DateTime.fromMillisecondsSinceEpoch(payload.expiresAtMs),
          null,
        ),
        isFalse,
      );
      expect(
        shouldShowRing(
          payload,
          DateTime.fromMillisecondsSinceEpoch(payload.expiresAtMs + 1),
          null,
        ),
        isFalse,
      );
      expect(
        shouldShowRing(
          payload,
          DateTime.fromMillisecondsSinceEpoch(payload.expiresAtMs - 1),
          null,
        ),
        isTrue,
      );
    });

    test('a stored ring at the same expiresAt is not shown again', () {
      final RingPayload payload = (parseRingPush(ring)! as ParsedRing).ring;
      final DateTime now = DateTime.fromMillisecondsSinceEpoch(
        payload.expiresAtMs - 1,
      );
      for (final ShownRingPhase phase in <ShownRingPhase>[
        ShownRingPhase.accepted,
        ShownRingPhase.declined,
        ShownRingPhase.cancelled,
      ]) {
        expect(
          shouldShowRing(
            payload,
            now,
            ShownRing(
              baseId: payload.baseId,
              callId: payload.callId,
              expiresAtMs: payload.expiresAtMs,
              phase: phase,
            ),
          ),
          isFalse,
        );
      }
    });

    test('an older expiresAt is not shown and a newer one is', () {
      final RingPayload payload = (parseRingPush(ring)! as ParsedRing).ring;
      final DateTime now = DateTime.fromMillisecondsSinceEpoch(
        payload.expiresAtMs - 1,
      );
      expect(
        shouldShowRing(
          payload,
          now,
          ShownRing(
            baseId: payload.baseId,
            callId: payload.callId,
            expiresAtMs: payload.expiresAtMs + 1,
            phase: ShownRingPhase.ringing,
          ),
        ),
        isFalse,
      );
      expect(
        shouldShowRing(
          payload,
          now,
          ShownRing(
            baseId: payload.baseId,
            callId: payload.callId,
            expiresAtMs: payload.expiresAtMs - 1,
            phase: ShownRingPhase.cancelled,
          ),
        ),
        isTrue,
      );
    });
  });

  group('isPendingAcceptReplay', () {
    const PendingRingAccept accept = PendingRingAccept(
      baseId: 'base1',
      callId: 'call1',
      expiresAtMs: 1700000030000,
    );

    test('drops once now is past expiry plus two minutes', () {
      expect(
        isPendingAcceptReplay(
          accept,
          DateTime.fromMillisecondsSinceEpoch(
            accept.expiresAtMs + pendingAcceptReplayGraceMs,
          ),
        ),
        isFalse,
      );
      expect(
        isPendingAcceptReplay(
          accept,
          DateTime.fromMillisecondsSinceEpoch(
            accept.expiresAtMs + pendingAcceptReplayGraceMs + 1,
          ),
        ),
        isTrue,
      );
    });
  });

  group('shouldCancelRing', () {
    const RingCancelPayload cancel = RingCancelPayload(
      baseId: 'base1',
      callId: 'call1',
      expiresAtMs: 1700000030000,
    );
    const ShownRing ringing = ShownRing(
      baseId: 'base1',
      callId: 'call1',
      expiresAtMs: 1700000030000,
      phase: ShownRingPhase.ringing,
    );

    test('matches only when base, call, and expiresAt all match', () {
      expect(shouldCancelRing(ringing, cancel), isTrue);
      expect(
        shouldCancelRing(ringing, const RingCancelPayload(
          baseId: 'other',
          callId: 'call1',
          expiresAtMs: 1700000030000,
        )),
        isFalse,
      );
      expect(
        shouldCancelRing(ringing, const RingCancelPayload(
          baseId: 'base1',
          callId: 'other',
          expiresAtMs: 1700000030000,
        )),
        isFalse,
      );
      expect(
        shouldCancelRing(ringing, const RingCancelPayload(
          baseId: 'base1',
          callId: 'call1',
          expiresAtMs: 1700000030001,
        )),
        isFalse,
      );
    });

    test('a cancel after accept does nothing', () {
      expect(
        shouldCancelRing(
          const ShownRing(
            baseId: 'base1',
            callId: 'call1',
            expiresAtMs: 1700000030000,
            phase: ShownRingPhase.accepted,
          ),
          cancel,
        ),
        isFalse,
      );
    });

    test('a cancel with no ring showing does nothing', () {
      expect(shouldCancelRing(null, cancel), isFalse);
    });
  });

  group('missedForRingCancel', () {
    test('only cancelled and call_ended post a missed notice', () {
      expect(missedForRingCancel(RingCancelReason.cancelled), isTrue);
      expect(missedForRingCancel(RingCancelReason.callEnded), isTrue);
      expect(missedForRingCancel(RingCancelReason.answered), isFalse);
      expect(missedForRingCancel(null), isFalse);
    });

    test('a reason is kept only for the three known values', () {
      RingCancelPayload cancelFor(String? reason) {
        final Map<String, String> data = <String, String>{
          'type': 'ring_cancel',
          'baseId': 'base1',
          'callId': 'call1',
          'expiresAt': '1700000030000',
          if (reason != null) 'reason': reason,
        };
        return (parseRingPush(data)! as ParsedRingCancel).cancel;
      }

      expect(cancelFor('answered').reason, RingCancelReason.answered);
      expect(cancelFor('cancelled').reason, RingCancelReason.cancelled);
      expect(cancelFor('call_ended').reason, RingCancelReason.callEnded);
      expect(cancelFor('room_finished').reason, isNull);
      expect(cancelFor(null).reason, isNull);
    });

    test('a cancel that is not still ringing does not match', () {
      const RingCancelPayload ended = RingCancelPayload(
        baseId: 'base1',
        callId: 'call1',
        expiresAtMs: 1700000030000,
        reason: RingCancelReason.callEnded,
      );
      expect(
        shouldCancelRing(
          const ShownRing(
            baseId: 'base1',
            callId: 'call1',
            expiresAtMs: 1700000030000,
            phase: ShownRingPhase.accepted,
          ),
          ended,
        ),
        isFalse,
      );
    });

    test('a cancel whose expiresAt differs does not match', () {
      expect(
        shouldCancelRing(
          const ShownRing(
            baseId: 'base1',
            callId: 'call1',
            expiresAtMs: 1700000030000,
            phase: ShownRingPhase.ringing,
          ),
          const RingCancelPayload(
            baseId: 'base1',
            callId: 'call1',
            expiresAtMs: 1700000030001,
            reason: RingCancelReason.cancelled,
          ),
        ),
        isFalse,
      );
    });
  });
}
