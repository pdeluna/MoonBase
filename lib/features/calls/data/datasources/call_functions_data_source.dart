import 'package:cloud_functions/cloud_functions.dart';

import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';

/// `joinCall` callable. Throws; the repository maps the error.
abstract class CallJoinDataSource {
  /// [callId] joins that call. Omitted, the server starts or rejoins the
  /// base's live call.
  Future<CallTicket> joinCall({
    required String baseId,
    String? callId,
  });
}

/// Calls `joinCall` on the injected [FirebaseFunctions].
///
/// [FirebaseFunctions.instance] is the default app in `us-central1`, which
/// is where the callable is deployed.
class CallFunctionsDataSource implements CallJoinDataSource {
  CallFunctionsDataSource({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  @override
  Future<CallTicket> joinCall({
    required String baseId,
    String? callId,
  }) async {
    final result = await _functions.httpsCallable('joinCall').call<Object?>(
      <String, dynamic>{
        'scope': <String, dynamic>{'type': 'base', 'id': baseId},
        if (callId != null) 'callId': callId,
      },
    );
    return parseJoinCallResponse(result.data);
  }
}

/// Parses `{callId, url, token}`.
///
/// Each field must be a non-empty string. A missing field, a non-string,
/// or an empty string is a [FormatException]. `CallId` asserts a non-empty
/// value, so an empty id is rejected here. The message does not include the
/// token or any other field value.
CallTicket parseJoinCallResponse(Object? data) {
  final callId = _nonEmptyString(data, 'callId');
  final url = _nonEmptyString(data, 'url');
  final token = _nonEmptyString(data, 'token');
  if (callId == null || url == null || token == null) {
    throw const FormatException(
      'joinCall response needs non-empty callId, url, and token',
    );
  }
  return CallTicket(callId: callId, url: url, token: token);
}

String? _nonEmptyString(Object? data, String key) {
  final Object? value;
  if (data is Map<String, dynamic>) {
    value = data[key];
  } else if (data is Map<Object?, Object?>) {
    value = data[key];
  } else {
    return null;
  }
  if (value is! String || value.isEmpty) return null;
  return value;
}
