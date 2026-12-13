import 'dart:async';

/// Schedules the single stop at `liveUntil`. Tests pass their own clock's alarm.
abstract class LiveAlarm {
  void schedule(Duration delay, void Function() fire);

  void cancel();
}

class TimerLiveAlarm implements LiveAlarm {
  Timer? _timer;

  @override
  void schedule(Duration delay, void Function() fire) {
    _timer?.cancel();
    _timer = Timer(delay, fire);
  }

  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}
