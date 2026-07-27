import 'dart:async';

import '../model/liquid_message.dart';

/// Decides when the delivery engine should drain its queue.
///
/// Policies are cooperative: the first one that sets [shouldFlush] to `true`
/// triggers a flush; every policy is then [reset].
abstract class FlushPolicy {
  bool _shouldFlush = false;

  /// Set by the delivery engine so a policy can wake it the moment a flush is
  /// due. Not intended to be assigned by policy implementations.
  void Function()? onFlushRequested;

  /// When `true`, the engine should flush pending deliveries.
  ///
  /// Assigning `true` notifies the engine immediately — policies are never
  /// polled, so a policy that is idle costs nothing.
  bool get shouldFlush => _shouldFlush;

  set shouldFlush(bool value) {
    if (_shouldFlush == value) return;
    _shouldFlush = value;
    if (value) onFlushRequested?.call();
  }

  /// Called once when the policy is attached to a running client.
  void start() {}

  /// Called for every message accepted into the delivery path (including
  /// batch-mode enqueues).
  void onEvent(LiquidMessage message) {}

  /// Called after a flush so the policy can restart its counters/timers.
  void reset() {
    shouldFlush = false;
  }

  /// Called when the client is disposed.
  void stop() {}
}

/// Signals a flush on every event. Useful with [DeliveryOptions.batchMode]
/// when you still want near-immediate drain (or as a no-op marker for docs).
class ImmediateFlushPolicy extends FlushPolicy {
  @override
  void onEvent(LiquidMessage message) {
    shouldFlush = true;
  }
}

/// Flushes after [count] events have been observed since the last flush.
class CountFlushPolicy extends FlushPolicy {
  /// Creates a policy that flushes every [count] events (minimum 1).
  CountFlushPolicy(this.count) : assert(count >= 1);

  /// Number of events between flushes.
  final int count;

  int _seen = 0;

  @override
  void onEvent(LiquidMessage message) {
    _seen++;
    if (_seen >= count) shouldFlush = true;
  }

  @override
  void reset() {
    super.reset();
    _seen = 0;
  }
}

/// Flushes on a wall-clock interval.
class TimerFlushPolicy extends FlushPolicy {
  /// Creates a policy that sets [shouldFlush] every [interval].
  TimerFlushPolicy(this.interval) : assert(interval > Duration.zero);

  /// Time between automatic flush signals.
  final Duration interval;

  Timer? _timer;

  @override
  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) {
      shouldFlush = true;
    });
  }

  @override
  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
