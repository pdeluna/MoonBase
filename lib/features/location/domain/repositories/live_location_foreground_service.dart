/// The app-owned Android location foreground service.
///
/// iOS has no service: [start] and [stop] do nothing there. The implementation
/// reports that.
abstract class LiveLocationForegroundService {
  /// [text] is the whole notification sentence, including the base and time.
  Future<void> start({required String text});

  Future<void> stop();

  /// The notification Stop action calls [onStop].
  void listenForStop(void Function() onStop);
}
