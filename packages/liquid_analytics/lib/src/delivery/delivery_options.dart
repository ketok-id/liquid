import 'delivery_store.dart';
import 'flush_policy.dart';

/// Configuration for offline queue, retry backoff, batching and lifecycle flush.
///
/// Defaults keep today's behaviour: deliver immediately after consent, and only
/// queue a message when a sink throws (then retry with exponential backoff).
/// Turn on [batchMode] plus [flushPolicies] to buffer successful path events
/// before fan-out — useful for HTTP-heavy sinks.
class DeliveryOptions {
  /// Creates delivery options.
  const DeliveryOptions({
    this.batchMode = false,
    this.flushPolicies = const [],
    this.store,
    this.maxAttempts = 5,
    this.initialBackoff = const Duration(seconds: 1),
    this.maxBackoff = const Duration(minutes: 5),
    this.maxQueueSize = 1000,
    this.retryInterval = const Duration(seconds: 30),
    this.flushOnBackground = true,
    this.persistDebounce = const Duration(milliseconds: 200),
  })  : assert(maxAttempts >= 1),
        assert(maxQueueSize >= 1);

  /// When `true`, consented messages are enqueued per sink and only delivered
  /// when a [flushPolicies] member (or [Liquid.flush]) drains the queue.
  ///
  /// When `false` (default), messages are delivered immediately; the queue is
  /// used only for failed deliveries awaiting retry.
  final bool batchMode;

  /// Policies that signal when to drain the queue. Empty means:
  /// - non-batch: no batching (immediate live delivery); retries use
  ///   [retryInterval]
  /// - batch: defaults to [CountFlushPolicy](20) + [TimerFlushPolicy](30s)
  final List<FlushPolicy> flushPolicies;

  /// Persistence backend. Defaults to [InMemoryDeliveryStore].
  final DeliveryStore? store;

  /// Maximum delivery attempts before an entry is dropped.
  final int maxAttempts;

  /// Backoff delay after the first failure (doubles each attempt).
  final Duration initialBackoff;

  /// Cap on exponential backoff.
  final Duration maxBackoff;

  /// Soft cap on queue length; oldest entries are dropped first.
  final int maxQueueSize;

  /// How often to poll the retry/batch queue when no flush policy fires.
  final Duration retryInterval;

  /// When `true`, [Liquid.flush] runs when the app is paused or detached.
  final bool flushOnBackground;

  /// How long to coalesce queue writes before persisting to [store].
  ///
  /// [DeliveryStore.save] replaces the whole queue, so writing on every enqueue
  /// costs O(n) per event and O(n²) across a burst of failures — precisely the
  /// outage the queue exists to survive. Debouncing collapses a burst into one
  /// write.
  ///
  /// The queue is always written on dispose and after a flush, so the exposure
  /// is limited to a hard process kill within this window. Set to
  /// [Duration.zero] for write-through persistence.
  final Duration persistDebounce;

  /// Effective policies after applying defaults for [batchMode].
  List<FlushPolicy> resolvePolicies() {
    if (flushPolicies.isNotEmpty) {
      return List<FlushPolicy>.of(flushPolicies);
    }
    if (batchMode) {
      return [
        CountFlushPolicy(20),
        TimerFlushPolicy(const Duration(seconds: 30)),
      ];
    }
    // Non-batch: only poll retries on an interval.
    return [TimerFlushPolicy(retryInterval)];
  }

  /// Backoff delay after [attempts] failures (1-based after first fail).
  Duration backoffFor(int attempts) {
    if (attempts <= 0) return Duration.zero;
    final shift = (attempts - 1).clamp(0, 16);
    final ms = initialBackoff.inMilliseconds * (1 << shift);
    final capped =
        ms > maxBackoff.inMilliseconds ? maxBackoff.inMilliseconds : ms;
    return Duration(milliseconds: capped);
  }
}
