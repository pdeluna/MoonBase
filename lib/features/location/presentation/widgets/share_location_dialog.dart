import 'package:flutter/material.dart';

/// Asked before the first share in a base. Pops true to share.
class ShareLocationDialog extends StatelessWidget {
  const ShareLocationDialog({super.key, required this.baseName});

  static const title = 'Share your location?';
  static const whenCopy =
      'It updates when you open MoonBase with this base selected. '
      'Live location, while it is on, keeps updating until its deadline.';
  static const stopCopy = 'Turn it off here any time. That deletes it.';
  static const cancelLabel = 'Cancel';
  static const shareLabel = 'Share';

  final String baseName;

  static String whoCopy(String baseName) =>
      'Everyone in $baseName will see where you are and how long ago it '
      'was taken.';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(whoCopy(baseName)),
          const SizedBox(height: 12),
          const Text(whenCopy),
          const SizedBox(height: 12),
          const Text(stopCopy),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text(shareLabel),
        ),
      ],
    );
  }
}
