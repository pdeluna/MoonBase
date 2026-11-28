import 'package:flutter/material.dart';

import 'package:moonbase_skeleton/core/presentation/debug_error_details.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';

/// How long an error snackbar stays up. Longer than the 4s default so a
/// multi-line message can actually be read.
const Duration kFailureSnackBarDuration = Duration(seconds: 6);

/// Shows [error] as a plain-copy, multi-line error snackbar.
///
/// - Copy comes from [userMessage] — never `toString()`, never truncated
///   (no `maxLines`; the snackbar grows to fit). [message] overrides it for
///   surfaces with situation-specific copy (e.g. the login screen's network
///   wording); the debug details still show the raw [error].
/// - [prefix] names the operation, e.g. `'Could not create base'` →
///   `Could not create base: <copy>`.
/// - [onRetry] adds an action labeled [actionLabel] (default **Retry**).
/// - When [kMoonbaseDebugUi] and [showDebugDetails] (default
///   [kMoonbaseDebugUi]) the body is long-pressable for the raw details
///   dialog and, if there is no retry action, a **Details** action is added.
///   The const is tested first so that action is absent from release builds.
///
/// Replaces any snackbar currently showing so errors never queue behind
/// success toasts.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showFailureSnackBar(
  BuildContext context,
  Object? error, {
  StackTrace? stackTrace,
  String? message,
  String? prefix,
  VoidCallback? onRetry,
  String actionLabel = 'Retry',
  bool showDebugDetails = kMoonbaseDebugUi,
}) {
  final scheme = Theme.of(context).colorScheme;
  final copy = message ?? userMessage(error);
  final text = prefix == null || prefix.isEmpty ? copy : '$prefix: $copy';

  final SnackBarAction? action;
  if (onRetry != null) {
    action = SnackBarAction(
      label: actionLabel,
      textColor: scheme.onError,
      onPressed: onRetry,
    );
  } else if (kMoonbaseDebugUi && showDebugDetails) {
    action = SnackBarAction(
      label: 'Details',
      textColor: scheme.onError,
      onPressed: () {
        if (!context.mounted) return;
        showDebugErrorDetails(
          context,
          error,
          stackTrace: stackTrace,
          enabled: showDebugDetails,
        );
      },
    );
  } else {
    action = null;
  }

  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      duration: kFailureSnackBarDuration,
      backgroundColor: scheme.error,
      content: DebugErrorDetails(
        error: error,
        stackTrace: stackTrace,
        enabled: showDebugDetails,
        child: Text(
          text,
          style: TextStyle(color: scheme.onError),
        ),
      ),
      action: action,
    ),
  );
}
