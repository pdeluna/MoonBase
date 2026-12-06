import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';
import 'package:moonbase_skeleton/features/chat/presentation/message_mutation_copy.dart';

void main() {
  test('timeout → queued-write sync copy', () {
    expect(
      messageMutationFailureCopy(const NetworkTimeoutFailure()),
      kQueuedWriteSyncCopy,
    );
  });

  test('other failures keep userMessage', () {
    const denied = PermissionDeniedFailure();
    expect(messageMutationFailureCopy(denied), userMessage(denied));

    const network = NetworkFailure('offline');
    expect(messageMutationFailureCopy(network), kNetworkErrorCopy);
  });
}
