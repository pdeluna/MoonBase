import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/device_lock.dart';
import 'package:moonbase_skeleton/features/chat/data/handle_chat_reply.dart';
import 'package:moonbase_skeleton/features/chat/data/reply_without_unlocking_prefs.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPresenter extends Mock implements ChatNotificationPresenter {}

class _MockDeviceLock extends Mock implements DeviceLock {}

class _MockSendMessage extends Mock implements SendMessage {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockPresenter presenter;
  late _MockDeviceLock deviceLock;
  late _MockSendMessage sendMessage;
  late SharedPreferences prefs;

  final Message okMessage = Message(
    id: const MessageId('m1'),
    baseId: const BaseId('base1'),
    userId: const UserId('bob'),
    content: 'hi',
    createdAt: DateTime.utc(2024, 1, 1),
  );

  setUpAll(() {
    registerFallbackValue(
      const SendMessageParams(
        baseId: BaseId('base1'),
        userId: UserId('bob'),
        content: 'x',
      ),
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    presenter = _MockPresenter();
    deviceLock = _MockDeviceLock();
    sendMessage = _MockSendMessage();

    when(
      () => presenter.appendOwnReply(
        baseId: any(named: 'baseId'),
        text: any(named: 'text'),
        baseName: any(named: 'baseName'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => presenter.appendStatus(
        baseId: any(named: 'baseId'),
        text: any(named: 'text'),
        baseName: any(named: 'baseName'),
      ),
    ).thenAnswer((_) async {});
    when(() => deviceLock.isDeviceLocked()).thenAnswer((_) async => false);
  });

  Future<void> runReply({
    String text = 'hello',
    String recipientUid = 'bob',
    String? currentUid = 'bob',
  }) {
    return handleChatReply(
      baseId: 'base1',
      recipientUid: recipientUid,
      text: text,
      presenter: presenter,
      deviceLock: deviceLock,
      prefs: prefs,
      sendMessage: sendMessage,
      readCurrentUid: () => currentUid,
      ensureFirebase: () async {},
    );
  }

  test('empty text does nothing', () async {
    await runReply(text: '   ');
    verifyNever(() => deviceLock.isDeviceLocked());
    verifyNever(
      () => presenter.appendOwnReply(
        baseId: any(named: 'baseId'),
        text: any(named: 'text'),
        baseName: any(named: 'baseName'),
      ),
    );
    verifyNever(
      () => presenter.appendStatus(
        baseId: any(named: 'baseId'),
        text: any(named: 'text'),
        baseName: any(named: 'baseName'),
      ),
    );
  });

  test('locked and reply-without-unlocking off shows unlock status', () async {
    when(() => deviceLock.isDeviceLocked()).thenAnswer((_) async => true);

    await runReply();

    verify(
      () => presenter.appendStatus(
        baseId: 'base1',
        text: 'Unlock your phone to reply.',
        baseName: any(named: 'baseName'),
      ),
    ).called(1);
    verifyNever(() => sendMessage(any()));
  });

  test('locked and reply-without-unlocking on still sends', () async {
    await prefs.setBool(replyWithoutUnlockingKey, true);
    when(() => deviceLock.isDeviceLocked()).thenAnswer((_) async => true);
    when(() => sendMessage(any())).thenAnswer(
      (_) async => Right(okMessage),
    );

    await runReply();

    verify(() => sendMessage(any())).called(1);
    verify(
      () => presenter.appendOwnReply(
        baseId: 'base1',
        text: 'hello',
        baseName: any(named: 'baseName'),
      ),
    ).called(1);
  });

  test('uid mismatch shows open-app status', () async {
    await runReply(currentUid: 'other');

    verify(
      () => presenter.appendStatus(
        baseId: 'base1',
        text: 'Open MoonBase to reply.',
        baseName: any(named: 'baseName'),
      ),
    ).called(1);
    verifyNever(() => sendMessage(any()));
  });

  test('Right appends the own reply', () async {
    when(() => sendMessage(any())).thenAnswer(
      (_) async => Right(okMessage),
    );

    await runReply();

    verify(
      () => presenter.appendOwnReply(
        baseId: 'base1',
        text: 'hello',
        baseName: any(named: 'baseName'),
      ),
    ).called(1);
  });

  test('NetworkTimeoutFailure appends sending-when-online', () async {
    when(() => sendMessage(any())).thenAnswer(
      (_) async => const Left(NetworkTimeoutFailure()),
    );

    await runReply();

    verify(
      () => presenter.appendOwnReply(
        baseId: 'base1',
        text: 'hello (sending when online)',
        baseName: any(named: 'baseName'),
      ),
    ).called(1);
  });

  test('other Left appends could-not-send status', () async {
    when(() => sendMessage(any())).thenAnswer(
      (_) async => const Left(NetworkFailure()),
    );

    await runReply();

    verify(
      () => presenter.appendStatus(
        baseId: 'base1',
        text: "Couldn't send. Open MoonBase to try again.",
        baseName: any(named: 'baseName'),
      ),
    ).called(1);
  });
}
