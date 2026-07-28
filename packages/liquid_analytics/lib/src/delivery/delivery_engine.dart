import 'dart:async';

import 'package:flutter/foundation.dart';

import '../consent/consent.dart';
import '../model/liquid_message.dart';
import '../sink/liquid_sink.dart';
import 'delivery_options.dart';
import 'delivery_store.dart';
import 'flush_policy.dart';
import 'lifecycle_flusher.dart';
import 'queued_entry.dart';

/// Fan-out + offline queue + flush policies for [Liquid].
class DeliveryEngine {
  /// Creates the engine. Call [start] after sinks are initialized.
  DeliveryEngine({
    required List<LiquidSink> sinks,
    required this.consent,
    required this.options,
    required this.onError,
    String Function()? idFactory,
  })  : _sinks = sinks,
        _idFactory = idFactory ?? DeliveryEngine._nextId,
        _store = options.store ?? InMemoryDeliveryStore();

  final List<LiquidSink> _sinks;

  /// Consent gate used to filter sinks per message.
  final ConsentController consent;

  /// Queue / batch / backoff configuration.
  final DeliveryOptions options;

  /// Called when a sink throws during deliver or flush.
  final void Function(Object error, StackTrace stackTrace, LiquidSink sink)
      onError;
  final String Function() _idFactory;
  final DeliveryStore _store;

  final List<QueuedEntry> _queue = [];
  late final List<FlushPolicy> _policies = options.resolvePolicies();
  LifecycleFlusher? _lifecycle;
  bool _started = false;
  Future<void>? _flushInFlight;
  Future<void>? _flushFollowUp;
  Timer? _persistTimer;
  bool _persistDirty = false;

  static int _idSeq = 0;

  static String _nextId() {
    _idSeq++;
    return '${DateTime.now().microsecondsSinceEpoch}_$_idSeq';
  }

  /// Number of entries waiting in the offline / batch queue.
  int get pendingCount => _queue.length;

  /// Loads the store, starts flush policies and lifecycle observation.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    // A store that cannot be read must never stop the app from starting: this
    // is awaited inside Liquid.init(). The bundled JsonDeliveryStore already
    // fails soft, but a host-supplied store is arbitrary code.
    var loaded = const <QueuedEntry>[];
    try {
      loaded = await _store.load();
    } on Object catch (error) {
      debugPrint('[liquid] delivery store failed to load, starting empty: '
          '$error');
    }
    // Prepend rather than replace: in release builds the `init()` assert in
    // Liquid is stripped, so events can already be queued by the time start()
    // runs. Stored entries are older, so they go first.
    _queue.insertAll(0, loaded);

    for (final policy in _policies) {
      // Policies wake the engine directly instead of being polled.
      policy.onFlushRequested = _onPolicyRequestedFlush;
      policy.start();
    }

    if (options.flushOnBackground) {
      _lifecycle = LifecycleFlusher(onFlush: flush)..bind();
    }
  }

  /// Delivers [message] to every capable, consented sink — immediately or via
  /// the batch queue, depending on [DeliveryOptions.batchMode].
  Future<void> deliver(LiquidMessage message) async {
    final targets = _targetsFor(message);
    if (targets.isEmpty) return;

    if (options.batchMode) {
      for (final sink in targets) {
        await _enqueue(
          QueuedEntry(
            id: _idFactory(),
            sinkId: sink.id,
            message: message,
          ),
        );
      }
      _onEvent(message);
      if (_policies.any((p) => p.shouldFlush)) {
        await flush();
      }
      return;
    }

    for (final sink in targets) {
      await _tryDeliver(sink, message);
    }
    _onEvent(message);
  }

  /// Drains due queue entries and calls [LiquidSink.flush] on every sink.
  ///
  /// Safe to call concurrently. A call made while a flush is already running
  /// does not no-op: it schedules exactly one follow-up pass, so entries queued
  /// after the running flush began are still drained before the returned future
  /// completes. Every caller that arrives mid-flush shares that follow-up.
  Future<void> flush() {
    final running = _flushInFlight;
    if (running == null) {
      final future = _runFlush();
      _flushInFlight = future;
      return future;
    }
    return _flushFollowUp ??= running.then((_) {
      _flushFollowUp = null;
      return flush();
    });
  }

  Future<void> _runFlush() async {
    try {
      await _drainQueue();
      for (final sink in _sinks) {
        try {
          await sink.flush();
        } catch (error, stackTrace) {
          onError(error, stackTrace, sink);
        }
      }
      for (final policy in _policies) {
        policy.reset();
      }
      // A flush is a durability point: never leave a drained queue only in
      // memory behind a pending debounce.
      await _persistNow();
    } finally {
      _flushInFlight = null;
    }
  }

  void _onPolicyRequestedFlush() {
    if (!_started) return;
    unawaited(flush());
  }

  /// Stops timers/lifecycle and persists the queue.
  Future<void> dispose() async {
    _lifecycle?.unbind();
    _lifecycle = null;
    for (final policy in _policies) {
      policy.onFlushRequested = null;
      policy.stop();
    }
    await _persistNow();
  }

  List<LiquidSink> _targetsFor(LiquidMessage message) {
    return [
      for (final sink in _sinks)
        if (sink.capabilities.contains(message.capability) &&
            consent.sinkAllowed(sink, message.category))
          sink,
    ];
  }

  LiquidSink? _sinkById(String id) {
    for (final sink in _sinks) {
      if (sink.id == id) return sink;
    }
    return null;
  }

  Future<void> _tryDeliver(LiquidSink sink, LiquidMessage message) async {
    try {
      await sink.deliver(message);
    } catch (error, stackTrace) {
      onError(error, stackTrace, sink);
      await _enqueue(
        QueuedEntry(
          id: _idFactory(),
          sinkId: sink.id,
          message: message,
          attempts: 1,
          nextAttemptAt: DateTime.now().add(options.backoffFor(1)),
        ),
      );
    }
  }

  Future<void> _enqueue(QueuedEntry entry) async {
    _queue.add(entry);
    while (_queue.length > options.maxQueueSize) {
      _queue.removeAt(0);
    }
    _schedulePersist();
  }

  Future<void> _drainQueue() async {
    if (_queue.isEmpty) return;
    final now = DateTime.now();
    final remaining = <QueuedEntry>[];
    // Draining awaits each sink, so events can be enqueued while it runs. Work
    // from a snapshot and re-attach later arrivals at the end, or they would be
    // discarded by the rebuild below.
    final snapshot = List<QueuedEntry>.of(_queue);
    final snapshotIds = {for (final entry in snapshot) entry.id};

    for (final entry in snapshot) {
      final sink = _sinkById(entry.sinkId);
      if (sink == null) {
        // Sink removed — drop the entry.
        continue;
      }
      // Consent is re-checked ahead of the retry schedule, not after it: an
      // entry still inside its backoff window must be dropped on revocation
      // rather than silently held for a later attempt.
      final verdict = _verdictFor(entry, sink);
      if (verdict == _QueueVerdict.drop) {
        continue; // revoked or re-routed since enqueue — drop for good
      }
      if (verdict == _QueueVerdict.hold) {
        remaining.add(entry); // undecided again — hold, do not send
        continue;
      }
      if (!entry.isDue(now)) {
        remaining.add(entry);
        continue;
      }
      try {
        await sink.deliver(entry.message);
        // success: drop
      } catch (error, stackTrace) {
        onError(error, stackTrace, sink);
        final attempts = entry.attempts + 1;
        if (attempts >= options.maxAttempts) {
          debugPrint(
            '[liquid] dropping message after $attempts failed attempts '
            'to sink "${sink.id}"',
          );
          continue;
        }
        remaining.add(
          entry.copyWith(
            attempts: attempts,
            nextAttemptAt: now.add(options.backoffFor(attempts)),
          ),
        );
      }
    }

    final arrivedDuringDrain =
        _queue.where((entry) => !snapshotIds.contains(entry.id)).toList();
    _queue
      ..clear()
      ..addAll(remaining)
      ..addAll(arrivedDuringDrain);
    // Consent can be revoked while the drain awaits a sink, after this entry
    // was already judged. Re-apply the verdict to the rebuilt queue so the
    // revocation is not undone by entries carried over in `remaining`.
    _removeRevoked();
    _schedulePersist();
  }

  /// Drops queued entries whose consent has been revoked or re-routed since
  /// they were enqueued, then persists immediately.
  ///
  /// The drain-time re-check stops a stale grant from *delivering*, but an
  /// entry that is never drained again would sit in the store indefinitely —
  /// retaining personal data after the user withdrew consent. [Liquid] calls
  /// this whenever consent changes.
  Future<void> purgeRevoked() async {
    if (!_removeRevoked()) return;
    // Written now rather than on the debounce: the point of the purge is to
    // stop retaining the data, and a process kill inside the debounce window
    // would leave it on disk.
    await _persistNow();
  }

  /// Removes every entry the current consent state rejects outright. Returns
  /// whether anything was removed.
  bool _removeRevoked() {
    if (_queue.isEmpty) return false;
    final before = _queue.length;
    _queue.removeWhere((entry) {
      final sink = _sinkById(entry.sinkId);
      if (sink == null) return true;
      return _verdictFor(entry, sink) == _QueueVerdict.drop;
    });
    return _queue.length != before;
  }

  /// What the current consent state says to do with an already-queued [entry]
  /// bound for [sink].
  ///
  /// Shared by the drain and the purge so the two can never disagree about
  /// what a revocation means.
  _QueueVerdict _verdictFor(QueuedEntry entry, LiquidSink sink) {
    final decision = consent.decisionFor(entry.message.category);
    if (decision == ConsentStatus.unknown) return _QueueVerdict.hold;
    if (decision == ConsentStatus.denied ||
        !consent.sinkAllowed(sink, entry.message.category)) {
      return _QueueVerdict.drop;
    }
    return _QueueVerdict.deliver;
  }

  void _onEvent(LiquidMessage message) {
    for (final policy in _policies) {
      policy.onEvent(message);
    }
  }

  /// Marks the queue dirty and schedules a write.
  ///
  /// [DeliveryStore.save] replaces the whole queue, so persisting on every
  /// enqueue is O(n) per event and O(n²) across a burst of failures — exactly
  /// the outage the queue exists to survive. Debouncing collapses a burst into
  /// a single write. [DeliveryOptions.persistDebounce] of [Duration.zero]
  /// restores write-through behaviour.
  void _schedulePersist() {
    _persistDirty = true;
    final debounce = options.persistDebounce;
    if (debounce == Duration.zero) {
      unawaited(_persist());
      return;
    }
    _persistTimer ??= Timer(debounce, () {
      _persistTimer = null;
      unawaited(_persist());
    });
  }

  /// Writes the queue now if anything changed since the last write.
  Future<void> _persist() async {
    if (!_persistDirty) return;
    _persistDirty = false;
    await _store.save(List.unmodifiable(_queue));
  }

  /// Cancels any pending debounce and writes immediately.
  Future<void> _persistNow() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    await _persist();
  }
}

/// What to do with an entry already sitting in the delivery queue.
enum _QueueVerdict {
  /// Consent still allows this entry through to its sink.
  deliver,

  /// The category is undecided again — keep the entry, but do not send it.
  hold,

  /// Consent was revoked or re-routed — discard the entry for good.
  drop,
}
