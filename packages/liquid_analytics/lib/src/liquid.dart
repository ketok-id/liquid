import 'dart:async';

import 'package:flutter/foundation.dart';

import 'consent/consent.dart';
import 'consent/consent_category.dart';
import 'delivery/delivery_engine.dart';
import 'delivery/delivery_options.dart';
import 'middleware/middleware.dart';
import 'model/liquid_event.dart';
import 'model/liquid_message.dart';
import 'sink/liquid_sink.dart';

/// Called when a sink throws while handling a message.
typedef LiquidErrorHandler = void Function(
  Object error,
  StackTrace stackTrace,
  LiquidSink sink,
);

/// The analytics client: one entry point that fans every event out to all
/// configured [sinks], through the [middleware] pipeline and the consent gate.
///
/// ```dart
/// final liquid = Liquid(
///   sinks: [FirebaseSink(), PostHogSink(apiKey: '…')],
///   middleware: [GlobalContext({'env': 'prod'})],
///   consent: ConsentPolicy(
///     requireOptIn: true,
///     map: {ConsentCategory.analytics: ['firebase', 'posthog']},
///   ),
/// );
/// await liquid.init();
///
/// liquid.track('checkout_started', {'cart_value': 42});
/// liquid.consent.grant(ConsentCategory.analytics); // buffered events replay
/// ```
class Liquid {
  /// Creates a client. Call [init] before emitting events.
  Liquid({
    required List<LiquidSink> sinks,
    List<LiquidMiddleware> middleware = const [],
    ConsentPolicy consent = const ConsentPolicy(),
    Map<String, Object?> context = const {},
    this.delivery = const DeliveryOptions(),
    this.onError,
  })  : _sinks = List.unmodifiable(sinks),
        _middleware = List.unmodifiable(middleware),
        _baseContext = Map.unmodifiable(context),
        consent = ConsentController(consent) {
    this.consent.addListener(_onConsentChanged);
    _engine = DeliveryEngine(
      sinks: _sinks,
      consent: this.consent,
      options: delivery,
      onError: _report,
    );
  }

  final List<LiquidSink> _sinks;
  final List<LiquidMiddleware> _middleware;
  final Map<String, Object?> _baseContext;

  /// Offline queue, batching and lifecycle flush configuration.
  final DeliveryOptions delivery;

  late final DeliveryEngine _engine;

  /// The consent gate. Mutate it (e.g. from a consent banner) to grant or deny
  /// categories; buffered events replay automatically when a category is
  /// granted.
  final ConsentController consent;

  /// Invoked when a sink throws. Defaults to a `debugPrint`.
  final LiquidErrorHandler? onError;

  final List<LiquidMessage> _buffer = [];
  String? _userId;
  bool _initialized = false;
  bool _disposed = false;

  /// Tail of the pipeline queue. See [_serialize].
  Future<void> _chain = Future<void>.value();

  /// Initializes all sinks and starts the delivery engine. Safe to call more
  /// than once.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    for (final sink in _sinks) {
      try {
        await sink.init();
      } catch (error, stackTrace) {
        _report(error, stackTrace, sink);
      }
    }
    await _engine.start();
  }

  /// Records a custom event.
  void track(String name, [Map<String, Object?> properties = const {}]) {
    _emit(LiquidMessage(
      type: LiquidMessageType.track,
      name: name,
      properties: properties,
      userId: _userId,
    ));
  }

  /// Records a typed [LiquidEvent].
  void log(LiquidEvent event) {
    _emit(LiquidMessage(
      type: LiquidMessageType.track,
      name: event.name,
      properties: event.properties,
      category: event.category,
      userId: _userId,
    ));
  }

  /// Records a screen/page view.
  void screen(String name, [Map<String, Object?> properties = const {}]) {
    _emit(LiquidMessage(
      type: LiquidMessageType.screen,
      name: name,
      properties: properties,
      userId: _userId,
    ));
  }

  /// Associates the current user with [userId] and optional [traits].
  void identify(String userId, [Map<String, Object?> traits = const {}]) {
    _userId = userId;
    _emit(LiquidMessage(
      type: LiquidMessageType.identify,
      name: userId,
      traits: traits,
      userId: userId,
    ));
  }

  /// Associates the current user with an account/organization [groupId].
  void group(String groupId, [Map<String, Object?> traits = const {}]) {
    _emit(LiquidMessage(
      type: LiquidMessageType.group,
      name: groupId,
      traits: traits,
      userId: _userId,
    ));
  }

  /// Merges the current anonymous identity into [newId].
  void alias(String newId) {
    _emit(LiquidMessage(
      type: LiquidMessageType.alias,
      name: newId,
      userId: _userId,
    ));
  }

  /// Clears the current user/session across all sinks. Always delivered
  /// (treated as [ConsentCategory.necessary]).
  Future<void> reset() async {
    _userId = null;
    _buffer.clear();
    await _serialize(() => _process(LiquidMessage(
          type: LiquidMessageType.reset,
          category: ConsentCategory.necessary,
        )));
  }

  /// Drains the offline/batch queue and flushes every sink to its backend.
  ///
  /// Waits for in-flight pipeline work first, so events emitted immediately
  /// before this call are included rather than racing it.
  Future<void> flush() async {
    await _chain;
    await _engine.flush();
  }

  /// Disposes the client, delivery engine and all sinks.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    consent.removeListener(_onConsentChanged);
    consent.dispose();
    await _chain; // let in-flight pipeline work reach the queue first
    await _engine.dispose();
    for (final sink in _sinks) {
      try {
        await sink.dispose();
      } catch (error, stackTrace) {
        _report(error, stackTrace, sink);
      }
    }
  }

  /// The number of messages currently held pending a consent decision.
  int get bufferedCount => _buffer.length;

  /// The number of messages waiting in the offline / batch delivery queue.
  int get pendingDeliveryCount => _engine.pendingCount;

  void _emit(LiquidMessage message) {
    assert(_initialized, 'Call Liquid.init() before emitting events.');
    unawaited(_serialize(() => _process(message)));
  }

  /// Appends [work] to the pipeline queue, returning a future for *this* unit
  /// of work.
  ///
  /// [LiquidMiddleware.apply] returns a `FutureOr`, so an asynchronous
  /// middleware would otherwise let a later event overtake an earlier one and
  /// reach the sinks out of order. Chaining preserves emission order, at the
  /// cost of making the pipeline sequential: a slow sink delays the events
  /// behind it. Use [DeliveryOptions.batchMode] for HTTP-heavy destinations so
  /// [LiquidSink.deliver] returns quickly.
  ///
  /// The chain itself never carries an error — one failing message must not
  /// poison every message after it.
  Future<void> _serialize(Future<void> Function() work) {
    final result = _chain.then((_) => work());
    _chain = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[liquid] pipeline error: $error');
      },
    );
    return result;
  }

  Future<void> _process(LiquidMessage message) async {
    var current = message.copyWith(
      context: {..._baseContext, ...message.context},
    );
    for (final middleware in _middleware) {
      final result = await middleware.apply(current);
      if (result == null) return; // dropped by middleware
      current = result;
    }
    await _deliver(current);
  }

  Future<void> _deliver(LiquidMessage message) async {
    switch (consent.decisionFor(message.category)) {
      case ConsentStatus.denied:
        return; // drop
      case ConsentStatus.unknown:
        if (consent.policy.bufferUntilDecision) _addToBuffer(message);
        return; // hold
      case ConsentStatus.granted:
        break; // fall through and deliver
    }
    await _engine.deliver(message);
  }

  void _addToBuffer(LiquidMessage message) {
    _buffer.add(message);
    final max = consent.policy.maxBuffer;
    while (_buffer.length > max) {
      _buffer.removeAt(0);
    }
  }

  void _onConsentChanged() {
    // Withdrawal has to stop retention, not just delivery. Events already in
    // the delivery queue are re-checked when it drains, but a queue that is
    // never drained again — offline, or the app is closed for good — would
    // otherwise keep them, on disk when a store is configured.
    unawaited(_engine.purgeRevoked());

    if (_buffer.isEmpty) return;
    final pending = List<LiquidMessage>.of(_buffer);
    _buffer.clear();
    for (final message in pending) {
      // Re-run the gate: granted messages deliver now, still-unknown ones are
      // re-buffered, denied ones are discarded. Serialized so the replay keeps
      // the order the events were originally emitted in.
      unawaited(_serialize(() => _deliver(message)));
    }
  }

  void _report(Object error, StackTrace stackTrace, LiquidSink sink) {
    final handler = onError;
    if (handler != null) {
      handler(error, stackTrace, sink);
    } else {
      debugPrint('[liquid] sink "${sink.id}" failed: $error');
    }
  }
}
