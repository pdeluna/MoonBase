import 'package:cloud_functions/cloud_functions.dart';

/// `setChatMute` callable. Throws; the repository maps the error.
abstract class ChatMuteRemoteDataSource {
  Future<void> setChatMute({
    required String baseId,
    required Object choice,
  });
}

/// Calls `setChatMute` on the injected [FirebaseFunctions].
///
/// [FirebaseFunctions.instance] is the default app in `us-central1`, where
/// the callable is deployed.
class ChatMuteFunctionsDataSource implements ChatMuteRemoteDataSource {
  ChatMuteFunctionsDataSource({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  @override
  Future<void> setChatMute({
    required String baseId,
    required Object choice,
  }) async {
    await _functions.httpsCallable('setChatMute').call<Object?>(
      <String, dynamic>{
        'baseId': baseId,
        'choice': choice,
      },
    );
  }
}
