import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/ring_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';

void main() {
  test('ring, ring everyone, and cancel build the callable body', () async {
    final bodies = <Map<String, dynamic>>[];
    final source = RingFunctionsDataSource(
      invoke: (body) async {
        bodies.add(body);
        return <String, dynamic>{'targets': <Object?>[]};
      },
    );

    await source.ringMember(baseId: 'base-1', callId: 'call-1', userId: 'cara');
    await source.ringEveryone(baseId: 'base-1', callId: 'call-1');
    await source.cancelRing(baseId: 'base-1', callId: 'call-1', userId: 'cara');

    expect(bodies, <Map<String, dynamic>>[
      ringCallBody(
        baseId: 'base-1',
        callId: 'call-1',
        action: 'ring',
        targetUid: 'cara',
      ),
      ringCallBody(
        baseId: 'base-1',
        callId: 'call-1',
        action: 'ring',
        targetUid: null,
      ),
      ringCallBody(
        baseId: 'base-1',
        callId: 'call-1',
        action: 'cancel',
        targetUid: 'cara',
      ),
    ]);
    expect(bodies[1]['target'], <String, dynamic>{'kind': 'base'});
    expect(
      bodies[2]['target'],
      <String, dynamic>{'kind': 'member', 'uid': 'cara'},
    );
  });

  test('parses outcomes and a platform-channel map', () {
    expect(
      parseRingCallResponse(<Object?, Object?>{
        'targets': <Object?>[
          <Object?, Object?>{
            'uid': 'cara',
            'outcome': 'ringing',
            'devices': 0,
          },
          <String, dynamic>{
            'uid': 'grace',
            'outcome': 'already_ringing',
            'devices': 2,
          },
          <String, dynamic>{
            'uid': 'bea',
            'outcome': 'limit_reached',
            'devices': 0,
          },
          <String, dynamic>{
            'uid': 'ada',
            'outcome': 'cancelled',
            'devices': 0,
          },
        ],
      }),
      const <RingTargetResult>[
        RingTargetResult(
          userId: UserId('cara'),
          outcome: RingOutcome.ringing,
          devices: 0,
        ),
        RingTargetResult(
          userId: UserId('grace'),
          outcome: RingOutcome.alreadyRinging,
          devices: 2,
        ),
        RingTargetResult(
          userId: UserId('bea'),
          outcome: RingOutcome.limitReached,
          devices: 0,
        ),
        RingTargetResult(
          userId: UserId('ada'),
          outcome: RingOutcome.cancelled,
          devices: 0,
        ),
      ],
    );
  });

  test('a malformed response is a FormatException', () {
    final bad = <Object?>[
      null,
      <String, dynamic>{},
      <String, dynamic>{'targets': 'nope'},
      <String, dynamic>{
        'targets': <Object?>[
          <String, dynamic>{'uid': '', 'outcome': 'ringing', 'devices': 0},
        ],
      },
      <String, dynamic>{
        'targets': <Object?>[
          <String, dynamic>{
            'uid': 'cara',
            'outcome': 'room_finished',
            'devices': 0,
          },
        ],
      },
      <String, dynamic>{
        'targets': <Object?>[
          <String, dynamic>{
            'uid': 'cara',
            'outcome': 'ringing',
            'devices': 1.5
          },
        ],
      },
    ];

    for (final data in bad) {
      expect(
        () => parseRingCallResponse(data),
        throwsFormatException,
      );
    }
  });
}
