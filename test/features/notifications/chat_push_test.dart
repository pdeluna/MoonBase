import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/chat_push.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/opened_push_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/keep_last.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';
import 'package:moonbase_skeleton/ring_push.dart';

void main() {
  group('parseChatPush', () {
    test('parses a well-formed chat_message', () {
      final ChatMessagePush? parsed = parseChatPush(<String, String>{
        'type': 'chat_message',
        'baseId': 'base1',
        'messageId': 'msg1',
        'baseName': 'Family',
        'senderName': 'Ada',
        'preview': 'hello',
        'recipientUid': 'bob',
        'sentAtMs': '1700000000000',
      });
      expect(parsed, isNotNull);
      expect(parsed!.baseId, 'base1');
      expect(parsed.preview, 'hello');
      expect(parsed.sentAtMs, 1700000000000);
    });

    test('rejects other types and blank ids', () {
      expect(parseChatPush(<String, String>{'type': 'ring'}), isNull);
      expect(
        parseChatPush(<String, String>{
          'type': 'chat_message',
          'baseId': '  ',
          'messageId': 'msg1',
        }),
        isNull,
      );
    });
  });

  group('deliverPush routing', () {
    test('routes chat_message to the chat presenter', () async {
      final _RecordingChat chat = _RecordingChat();
      final _RecordingRing ring = _RecordingRing();

      await deliverPush(
        data: <String, String>{
          'type': 'chat_message',
          'baseId': 'base1',
          'messageId': 'msg1',
          'baseName': 'Family',
          'senderName': 'Ada',
          'preview': 'hi',
          'recipientUid': 'bob',
          'sentAtMs': '1',
        },
        chatPresenter: chat,
        ringPresenter: ring,
      );

      expect(chat.shown, 1);
      expect(ring.shown, 0);
    });

    test('routes ring to the ring presenter and ignores unknown types',
        () async {
      final _RecordingChat chat = _RecordingChat();
      final _RecordingRing ring = _RecordingRing();

      await deliverPush(
        data: <String, String>{
          'type': 'ring',
          'baseId': 'base1',
          'callId': 'call1',
          'callerName': 'Ada',
          'baseName': 'Family',
          'expiresAt': '9999999999999',
        },
        chatPresenter: chat,
        ringPresenter: ring,
      );
      await deliverPush(
        data: <String, String>{'type': 'call_started', 'baseId': 'base1'},
        chatPresenter: chat,
        ringPresenter: ring,
      );

      expect(chat.shown, 0);
      expect(ring.shown, 1);
    });

    test('suppresses chat when the base is visible', () async {
      final _RecordingChat chat = _RecordingChat();

      await deliverChatPush(
        data: <String, String>{
          'type': 'chat_message',
          'baseId': 'base1',
          'messageId': 'msg1',
          'baseName': 'Family',
          'senderName': 'Ada',
          'preview': 'hi',
          'recipientUid': 'bob',
          'sentAtMs': '1',
        },
        presenter: chat,
        visibleBaseId: 'base1',
      );

      expect(chat.shown, 0);
    });
  });

  group('keepLastN', () {
    test('keeps the last 6', () {
      expect(keepLastN(<int>[1, 2, 3, 4, 5, 6, 7, 8], 6), <int>[3, 4, 5, 6, 7, 8]);
      expect(keepLastN(<int>[1, 2], 6), <int>[1, 2]);
    });
  });

  group('notificationBaseId', () {
    test('maps call_started and chat_message taps to a base id', () {
      expect(
        notificationBaseId(
          const OpenedPushMessage(
            data: <String, String>{
              'type': 'call_started',
              'baseId': 'base-family',
            },
          ),
        ),
        'base-family',
      );
      expect(
        notificationBaseId(
          const OpenedPushMessage(
            data: <String, String>{
              'type': 'chat_message',
              'baseId': 'base-family',
            },
          ),
        ),
        'base-family',
      );
      expect(
        notificationBaseId(
          const OpenedPushMessage(
            data: <String, String>{'type': 'ring', 'baseId': 'base-family'},
          ),
        ),
        isNull,
      );
    });
  });
}

class _RecordingChat implements ChatNotificationPresenter {
  int shown = 0;

  @override
  Future<void> showMessage({
    required String baseId,
    required String baseName,
    required String senderName,
    required String preview,
    required String recipientUid,
    DateTime? sentAt,
  }) async {
    shown += 1;
  }

  @override
  Future<void> appendOwnReply({
    required String baseId,
    required String text,
    String? baseName,
  }) async {}

  @override
  Future<void> appendStatus({
    required String baseId,
    required String text,
    String? baseName,
  }) async {}

  @override
  Future<void> clearBase(String baseId) async {}
}

class _RecordingRing implements RingPresenter {
  int shown = 0;

  @override
  Future<void> show(RingPayload ring) async {
    shown += 1;
  }

  @override
  Future<ShownRing?> current(String baseId, String callId) async => null;

  @override
  Future<void> cancel(RingCancelPayload cancel) async {}

  @override
  Future<void> showMissed({
    required String baseId,
    required String callId,
    required String callerName,
  }) async {}

  @override
  Future<PendingRingAccept?> readAndClearPendingAccept() async => null;

  @override
  Future<String?> readAndClearPendingBaseOpen() async => null;

  @override
  Stream<void> get pendingChanges => const Stream<void>.empty();

  @override
  Future<void> setAppearance(RingAppearance appearance) async {}

  @override
  Future<void> setAnswerWithoutUnlocking(bool enabled) async {}

  @override
  Future<LockedCall?> readLockedCall() async => null;

  @override
  Future<void> endLockedCall() async {}

  @override
  Future<void> requestDismissKeyguard() async {}

  @override
  Stream<LockedCall?> get lockedCallChanges =>
      const Stream<LockedCall?>.empty();
}
