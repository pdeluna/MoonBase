import 'package:cloud_functions/cloud_functions.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';

/// `ringCall` callable. Throws; the repository maps the error.
abstract class RingCallDataSource {
  Future<List<RingTargetResult>> ringMember({
    required String baseId,
    required String callId,
    required String userId,
  });

  Future<List<RingTargetResult>> ringEveryone({
    required String baseId,
    required String callId,
  });

  Future<List<RingTargetResult>> cancelRing({
    required String baseId,
    required String callId,
    required String userId,
  });
}

/// Calls `ringCall` on the injected [FirebaseFunctions].
///
/// [FirebaseFunctions.instance] is the default app in `us-central1`, which
/// is where the callable is deployed. [invoke] replaces that call in tests.
class RingFunctionsDataSource implements RingCallDataSource {
  RingFunctionsDataSource({
    FirebaseFunctions? functions,
    Future<Object?> Function(Map<String, dynamic> body)? invoke,
  })  : _functions = functions,
        _invoke = invoke;

  final FirebaseFunctions? _functions;
  final Future<Object?> Function(Map<String, dynamic> body)? _invoke;

  @override
  Future<List<RingTargetResult>> ringMember({
    required String baseId,
    required String callId,
    required String userId,
  }) {
    return _call(
      ringCallBody(
        baseId: baseId,
        callId: callId,
        action: 'ring',
        targetUid: userId,
      ),
    );
  }

  @override
  Future<List<RingTargetResult>> ringEveryone({
    required String baseId,
    required String callId,
  }) {
    return _call(
      ringCallBody(
        baseId: baseId,
        callId: callId,
        action: 'ring',
        targetUid: null,
      ),
    );
  }

  @override
  Future<List<RingTargetResult>> cancelRing({
    required String baseId,
    required String callId,
    required String userId,
  }) {
    return _call(
      ringCallBody(
        baseId: baseId,
        callId: callId,
        action: 'cancel',
        targetUid: userId,
      ),
    );
  }

  Future<List<RingTargetResult>> _call(Map<String, dynamic> body) async {
    final invoke = _invoke;
    final Object? data;
    if (invoke != null) {
      data = await invoke(body);
    } else {
      final result = await (_functions ?? FirebaseFunctions.instance)
          .httpsCallable('ringCall')
          .call<Object?>(body);
      data = result.data;
    }
    return parseRingCallResponse(data);
  }
}

/// Body of `ringCall`. A null [targetUid] rings the whole base.
Map<String, dynamic> ringCallBody({
  required String baseId,
  required String callId,
  required String action,
  required String? targetUid,
}) {
  return <String, dynamic>{
    'scope': <String, dynamic>{'type': 'base', 'id': baseId},
    'callId': callId,
    'action': action,
    'target': targetUid == null
        ? <String, dynamic>{'kind': 'base'}
        : <String, dynamic>{'kind': 'member', 'uid': targetUid},
  };
}

/// Parses `{targets: [{uid, outcome, devices}]}`.
///
/// A missing list, a target that is not a map, an empty uid, an unknown
/// outcome, or a devices value that is not an int is a [FormatException].
List<RingTargetResult> parseRingCallResponse(Object? data) {
  final targets = _field(data, 'targets');
  if (targets is! List<Object?>) {
    throw const FormatException('ringCall response needs targets');
  }
  return [for (final target in targets) _target(target)];
}

RingTargetResult _target(Object? raw) {
  final uid = _field(raw, 'uid');
  final outcome = _outcome(_field(raw, 'outcome'));
  final devices = _field(raw, 'devices');
  if (uid is! String || uid.isEmpty || outcome == null || devices is! int) {
    throw const FormatException(
      'ringCall target needs uid, outcome, and devices',
    );
  }
  return RingTargetResult(
    userId: UserId(uid),
    outcome: outcome,
    devices: devices,
  );
}

RingOutcome? _outcome(Object? raw) {
  switch (raw) {
    case 'ringing':
      return RingOutcome.ringing;
    case 'already_ringing':
      return RingOutcome.alreadyRinging;
    case 'limit_reached':
      return RingOutcome.limitReached;
    case 'cancelled':
      return RingOutcome.cancelled;
    default:
      return null;
  }
}

Object? _field(Object? data, String key) {
  if (data is Map<String, dynamic>) return data[key];
  if (data is Map<Object?, Object?>) return data[key];
  return null;
}
