import 'package:flutter/material.dart';

/// Asks before signing out. Signing out also unregisters this phone from
/// push, so an accidental tap would stop notifications until the next
/// sign-in.
///
/// Returns true only when the person chooses Sign out.
Future<bool> confirmSignOut(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Sign out of MoonBase?'),
        content: const Text(
          "You won't get notifications on this phone until you sign in again.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      );
    },
  );
  return confirmed == true;
}
