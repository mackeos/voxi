/// Timers as the connection uses them, behind an interface.
///
/// The connection runs its keepalive and its resends on timers. Tests drive
/// a [FakeScheduler] instead of waiting in real time.
library;

import 'dart:async';

abstract interface class ScheduledTask {
  bool get isActive;

  void cancel();
}

abstract interface class Scheduler {
  /// Milliseconds since the scheduler was made, always moving forward.
  int get nowMillis;

  /// Runs [callback] once, after [delay].
  ScheduledTask setTimeout(Duration delay, void Function() callback);
}

/// Real time.
class RealScheduler implements Scheduler {
  final Stopwatch _clock = Stopwatch()..start();

  @override
  int get nowMillis => _clock.elapsedMilliseconds;

  @override
  ScheduledTask setTimeout(Duration delay, void Function() callback) {
    final timer = Timer(delay, callback);
    return _TimerTask(timer);
  }
}

class _TimerTask implements ScheduledTask {
  _TimerTask(this._timer);

  final Timer _timer;

  @override
  bool get isActive => _timer.isActive;

  @override
  void cancel() => _timer.cancel();
}

/// Time that moves only when [elapse] is called.
///
/// Tasks run in the order they come due; those due at the same moment run in
/// the order they were scheduled. A task scheduled from a task due at the
/// same moment with no delay runs at that moment too.
class FakeScheduler implements Scheduler {
  final List<_Entry> _queue = [];
  int _now = 0;
  int _sequence = 0;

  @override
  int get nowMillis => _now;

  @override
  ScheduledTask setTimeout(Duration delay, void Function() callback) {
    final entry = _Entry(_now + delay.inMilliseconds, _sequence++, callback);
    _queue.add(entry);
    return entry;
  }

  /// Moves time forward by [duration], running every task that comes due.
  void elapse(Duration duration) {
    final target = _now + duration.inMilliseconds;
    while (true) {
      _Entry? next;
      for (final entry in _queue) {
        if (!entry.isActive || entry.due > target) continue;
        if (next == null ||
            entry.due < next.due ||
            (entry.due == next.due && entry.sequence < next.sequence)) {
          next = entry;
        }
      }
      if (next == null) break;
      _queue.remove(next);
      if (next.due > _now) _now = next.due;
      next.run();
    }
    _now = target;
  }

  /// How many tasks are waiting.
  int get pendingCount => _queue.where((entry) => entry.isActive).length;
}

class _Entry implements ScheduledTask {
  _Entry(this.due, this.sequence, this._callback);

  final int due;
  final int sequence;
  void Function()? _callback;

  @override
  bool get isActive => _callback != null;

  void run() {
    final callback = _callback;
    if (callback == null) return;
    _callback = null;
    callback();
  }

  @override
  void cancel() => _callback = null;
}
