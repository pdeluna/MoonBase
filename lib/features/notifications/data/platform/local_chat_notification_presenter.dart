import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:moonbase_skeleton/chat_push.dart';
import 'package:moonbase_skeleton/features/notifications/domain/chat_notification_payload.dart';
import 'package:moonbase_skeleton/features/notifications/domain/keep_last.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';

const String kChatMessagesChannelId = 'chat_messages_v1';
const String kChatMessagesChannelName = 'Chat messages';
const String kChatNotificationGroupKey = 'moonbase_chat';
const String kChatReplyActionId = 'CHAT_REPLY';

/// Fixed id; Android uniqueness is (id, tag) with [tag] = baseId.
const int kChatNotificationId = 4101;

const int kChatStackMaxMessages = 6;

const InitializationSettings kChatFlnInitializationSettings =
    InitializationSettings(
  android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  iOS: DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  ),
);

/// Shared plugin for main-isolate init and Android local display.
final FlutterLocalNotificationsPlugin chatLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

/// Injected initialize for tests. Production uses [_plugin.initialize].
typedef ChatFlnInitialize = Future<bool?> Function({
  required InitializationSettings settings,
  DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  DidReceiveBackgroundNotificationResponseCallback?
      onDidReceiveBackgroundNotificationResponse,
});

/// Android FLN adapter. Stacks via the live [MessagingStyleInformation].
class LocalChatNotificationPresenter implements ChatNotificationPresenter {
  LocalChatNotificationPresenter({
    FlutterLocalNotificationsPlugin? plugin,
    ChatFlnInitialize? initialize,
  })  : _plugin = plugin ?? chatLocalNotificationsPlugin,
        _initializePlugin = initialize;

  final FlutterLocalNotificationsPlugin _plugin;
  final ChatFlnInitialize? _initializePlugin;

  Future<void>? _init;
  DidReceiveNotificationResponseCallback? _onResponse;

  /// Foreground tap/action handler. Set before anything awaits init.
  /// Background isolates never set this.
  set onResponse(DidReceiveNotificationResponseCallback? handler) {
    _onResponse = handler;
  }

  /// Single-flight init. Always registers [flnChatNotificationBackground].
  Future<void> ensureInitialized() => _init ??= _initialize();

  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() {
    return _plugin.getNotificationAppLaunchDetails();
  }

  Future<void> _initialize() async {
    final ChatFlnInitialize run = _initializePlugin ?? _pluginInitialize;
    await run(
      settings: kChatFlnInitializationSettings,
      onDidReceiveNotificationResponse: _onResponse,
      onDidReceiveBackgroundNotificationResponse: flnChatNotificationBackground,
    );
  }

  Future<bool?> _pluginInitialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) {
    return _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          onDidReceiveBackgroundNotificationResponse,
    );
  }

  @override
  Future<void> showMessage({
    required String baseId,
    required String baseName,
    required String senderName,
    required String preview,
    required String recipientUid,
    DateTime? sentAt,
  }) async {
    await ensureInitialized();
    final List<Message> messages = await _readStack(baseId);
    messages.add(
      Message(
        preview,
        sentAt ?? DateTime.now(),
        Person(name: senderName),
      ),
    );
    await _showStack(
      baseId: baseId,
      baseName: baseName,
      recipientUid: recipientUid,
      messages: keepLastN(messages, kChatStackMaxMessages),
    );
  }

  @override
  Future<void> appendOwnReply({
    required String baseId,
    required String text,
    String? baseName,
  }) async {
    await ensureInitialized();
    final MessagingStyleInformation? style = await _readStyle(baseId);
    final List<Message> messages =
        List<Message>.of(style?.messages ?? const <Message>[]);
    // null person = "you" in MessagingStyle (see FLN Message.person docs).
    messages.add(Message(text, DateTime.now(), null));
    await _showStack(
      baseId: baseId,
      baseName: _resolveBaseName(baseName, style),
      recipientUid: await _readRecipientUid(baseId),
      messages: keepLastN(messages, kChatStackMaxMessages),
      silent: true,
    );
  }

  @override
  Future<void> appendStatus({
    required String baseId,
    required String text,
    String? baseName,
  }) async {
    await ensureInitialized();
    final MessagingStyleInformation? style = await _readStyle(baseId);
    final List<Message> messages =
        List<Message>.of(style?.messages ?? const <Message>[]);
    messages.add(
      Message(text, DateTime.now(), const Person(name: 'MoonBase', bot: true)),
    );
    await _showStack(
      baseId: baseId,
      baseName: _resolveBaseName(baseName, style),
      recipientUid: await _readRecipientUid(baseId),
      messages: keepLastN(messages, kChatStackMaxMessages),
      silent: true,
    );
  }

  @override
  Future<void> clearBase(String baseId) async {
    await ensureInitialized();
    await _plugin.cancel(id: kChatNotificationId, tag: baseId);
  }

  Future<List<Message>> _readStack(String baseId) async {
    final MessagingStyleInformation? style = await _readStyle(baseId);
    return List<Message>.of(style?.messages ?? const <Message>[]);
  }

  Future<MessagingStyleInformation?> _readStyle(String baseId) {
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    return android?.getActiveNotificationMessagingStyle(
          id: kChatNotificationId,
          tag: baseId,
        ) ??
        Future<MessagingStyleInformation?>.value(null);
  }

  Future<String> _readRecipientUid(String baseId) async {
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    final List<ActiveNotification>? active =
        await android?.getActiveNotifications();
    if (active == null) return '';
    for (final ActiveNotification notification in active) {
      if (notification.id == kChatNotificationId &&
          notification.tag == baseId) {
        return parseChatNotificationPayload(notification.payload)
                ?.recipientUid ??
            '';
      }
    }
    return '';
  }

  String _resolveBaseName(String? baseName, MessagingStyleInformation? style) {
    final String? fromArg = baseName?.trim();
    if (fromArg != null && fromArg.isNotEmpty) return fromArg;
    final String? fromStyle = style?.conversationTitle?.trim();
    if (fromStyle != null && fromStyle.isNotEmpty) return fromStyle;
    return 'MoonBase';
  }

  Future<void> _showStack({
    required String baseId,
    required String baseName,
    required String recipientUid,
    required List<Message> messages,
    bool silent = false,
  }) async {
    const Person me = Person(name: 'You');
    final MessagingStyleInformation style = MessagingStyleInformation(
      me,
      conversationTitle: baseName,
      groupConversation: true,
      messages: messages,
    );
    final AndroidNotificationDetails android = AndroidNotificationDetails(
      kChatMessagesChannelId,
      kChatMessagesChannelName,
      channelDescription: 'Chat messages from your bases',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.message,
      visibility: NotificationVisibility.private,
      tag: baseId,
      groupKey: kChatNotificationGroupKey,
      styleInformation: style,
      playSound: !silent,
      enableVibration: !silent,
      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction(
          kChatReplyActionId,
          'Reply',
          inputs: <AndroidNotificationActionInput>[
            AndroidNotificationActionInput(label: 'Reply'),
          ],
          cancelNotification: false,
          showsUserInterface: false,
        ),
      ],
    );
    await _plugin.show(
      id: kChatNotificationId,
      title: baseName,
      body: messages.isEmpty ? null : messages.last.text,
      notificationDetails: NotificationDetails(android: android),
      payload: encodeChatNotificationPayload(
        baseId: baseId,
        recipientUid: recipientUid,
      ),
    );
  }
}
