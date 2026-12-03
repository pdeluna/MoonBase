import 'package:cloud_functions/cloud_functions.dart';

/// `playChatGame` callable. Throws; the repository maps the error.
abstract class ChatGameRemoteDataSource {
  /// Returns the id of the message the server wrote (equal to [requestId]).
  Future<String> playChatGame({
    required String baseId,
    required String requestId,
    required Map<String, Object?> request,
  });
}

/// Calls `playChatGame` on the injected [FirebaseFunctions].
///
/// [FirebaseFunctions.instance] is the default app in `us-central1`, where
/// the callable is deployed.
class ChatGameFunctionsDataSource implements ChatGameRemoteDataSource {
  ChatGameFunctionsDataSource({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  @override
  Future<String> playChatGame({
    required String baseId,
    required String requestId,
    required Map<String, Object?> request,
  }) async {
    final result = await _functions.httpsCallable('playChatGame').call<Object?>(
      <String, dynamic>{
        'baseId': baseId,
        'requestId': requestId,
        'request': request,
      },
    );
    return parsePlayChatGameResponse(result.data);
  }
}

/// Parses `{messageId}`. A missing or empty id is a [FormatException].
String parsePlayChatGameResponse(Object? data) {
  if (data is Map) {
    final id = data['messageId'];
    if (id is String && id.isNotEmpty) return id;
  }
  throw const FormatException(
    'playChatGame response needs a non-empty messageId',
  );
}
