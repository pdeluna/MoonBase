import 'dart:async';

import 'package:flutter/widgets.dart';

String formatCallElapsed(Duration d) {
  final int total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final int h = total ~/ 3600;
  final int m = (total % 3600) ~/ 60;
  final int s = total % 60;
  final String ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// Elapsed call time that ticks once per second from [since].
class CallElapsedText extends StatefulWidget {
  const CallElapsedText({
    super.key,
    required this.since,
    this.now = DateTime.now,
  });

  final DateTime since;
  final DateTime Function() now;

  @override
  State<CallElapsedText> createState() => _CallElapsedTextState();
}

class _CallElapsedTextState extends State<CallElapsedText> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(formatCallElapsed(widget.now().difference(widget.since)));
  }
}
