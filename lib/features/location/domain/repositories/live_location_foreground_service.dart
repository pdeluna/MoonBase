/// The app-owned Android location foreground service.
///
/// iOS has no service: [start] and [stop] do nothing there. The implementation
/// reports that.
abstract class LiveLocationForegroundService {
  /// Shows the ongoing notification. [title] names the base. [body] is the
  /// stillness sentence.
  Future<void> start({required String title, required String body});

  Future<void> stop();

  /// A one-shot notification when Live stops on its own. Tapping it opens
  /// the Location tab. iOS has no local-notification path here, so this
  /// does nothing there.
  Future<void> showStopped({required String title, required String body});

  /// The notification Stop action calls [onStop]. [onStartFailed] runs when
  /// Android could not start the foreground service. [onNotificationsBlocked]
  /// runs when notifications are off; the service still starts.
  void listenForStop(
    void Function() onStop, {
    void Function()? onStartFailed,
    void Function()? onNotificationsBlocked,
  });
}
