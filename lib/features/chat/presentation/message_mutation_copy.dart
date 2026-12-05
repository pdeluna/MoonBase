import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';

/// Shown when an edit or delete Future never completed ([NetworkTimeoutFailure]).
/// Firestore may still have queued the write in the local cache; it will
/// sync when connectivity returns. Not used for permission / validation
/// failures — those keep [userMessage].
const String kQueuedWriteSyncCopy =
    "Saved on this phone. It'll sync when you're back online.";

/// User-facing copy for edit/delete outcomes. Timeouts are not treated as
/// hard failures because the SDK keeps the pending write.
String messageMutationFailureCopy(Failure failure) {
  if (failure is NetworkTimeoutFailure) return kQueuedWriteSyncCopy;
  return userMessage(failure);
}
