import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/chat/data/platform/chat_reply_bridge.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/reply_without_unlocking_providers.dart';

/// Mirrors the reply-without-unlocking setting to iOS (no-op off iOS).
class ReplyWithoutUnlockingSync extends ConsumerStatefulWidget {
  const ReplyWithoutUnlockingSync({
    super.key,
    required this.child,
    this.bridge,
  });

  final Widget child;
  final ChatReplyBridge? bridge;

  @override
  ConsumerState<ReplyWithoutUnlockingSync> createState() =>
      _ReplyWithoutUnlockingSyncState();
}

class _ReplyWithoutUnlockingSyncState
    extends ConsumerState<ReplyWithoutUnlockingSync> {
  bool? _sent;
  late final ChatReplyBridge _bridge = widget.bridge ?? ChatReplyBridge();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queue(ref.read(replyWithoutUnlockingProvider));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(replyWithoutUnlockingProvider, (_, bool enabled) {
      _queue(enabled);
    });
    return widget.child;
  }

  void _queue(bool enabled) {
    if (_sent == enabled) return;
    _sent = enabled;
    unawaited(_send(enabled));
  }

  Future<void> _send(bool enabled) async {
    try {
      await _bridge.setReplyWithoutUnlocking(enabled);
    } catch (error, stackTrace) {
      debugPrint('reply without unlocking sync failed: $error\n$stackTrace');
      if (_sent == enabled) _sent = null;
    }
  }
}
