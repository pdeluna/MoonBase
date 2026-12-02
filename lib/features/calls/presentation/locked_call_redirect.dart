import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';

/// While a locked-call claim is held, only `/splash` and that call route are
/// allowed. Every other destination is rewritten to the call; when the app is
/// already on that call, [onRequestDismiss] runs so the keyguard can unlock.
String? lockedCallRedirect({
  required LockedCall? claim,
  required String requestedPath,
  required String currentPath,
  required void Function() onRequestDismiss,
}) {
  if (claim == null) return null;
  final String callPath = callLocation(claim.baseId);
  if (requestedPath == '/splash' || requestedPath == callPath) return null;
  if (currentPath == callPath) onRequestDismiss();
  return callPath;
}
