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
  Timer? _policyPoll;
  bool _started = false;
  bool _flushing = false;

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

    final loaded = await _store.load();
    _queue
      ..clear()
      ..addAll(loaded);

    for (final policy in _policies) {
      policy.start();
    }

    // Poll policies that set flags asynchronously (timers).
    _policyPoll = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_policies.any((p) => p.shouldFlush)) {
        unawaited(flush());
      }
    });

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
  Future<void> flush() async {
    if (_flushing) return;
    _flushing = true;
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
    } finally {
      _flushing = false;
    }
  }

  /// Stops timers/lifecycle and persists the queue.
  Future<void> dispose() async {
    _policyPoll?.cancel();
    _policyPoll = null;
    _lifecycle?.unbind();
    _lifecycle = null;
    for (final policy in _policies) {
      policy.stop();
    }
    await _persist();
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
    await _persist();
  }

  Future<void> _drainQueue() async {
    if (_queue.isEmpty) return;
    final now = DateTime.now();
    final remaining = <QueuedEntry>[];

    for (final entry in List<QueuedEntry>.of(_queue)) {
      if (!entry.isDue(now)) {
        remaining.add(entry);
        continue;
      }
      final sink = _sinkById(entry.sinkId);
      if (sink == null) {
        // Sink removed — drop the entry.
        continue;
      }
      // Re-check consent. The queue outlives the decision that admitted the
      // entry — and it is persisted, so a revocation can arrive in a later
      // launch. Never deliver on a stale grant.
      final decision = consent.decisionFor(entry.message.category);
      if (decision == ConsentStatus.unknown) {
        remaining.add(entry); // undecided again — hold, do not send
        continue;
      }
      if (decision == ConsentStatus.denied ||
          !consent.sinkAllowed(sink, entry.message.category)) {
        continue; // revoked or re-routed since enqueue — drop for good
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

    _queue
      ..clear()
      ..addAll(remaining);
    await _persist();
  }

  void _onEvent(LiquidMessage message) {
    for (final policy in _policies) {
      policy.onEvent(message);
    }
  }

  Future<void> _persist() => _store.save(List.unmodifiable(_queue));
}
