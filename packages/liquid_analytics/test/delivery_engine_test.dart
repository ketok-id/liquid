// Regression tests for the 0.2.1 delivery-engine hardening.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
// The engine is intentionally not exported; reached directly to test start().
import 'package:liquid_analytics/src/delivery/delivery_engine.dart';

/// Counts how many times the queue is written.
class _CountingStore implements DeliveryStore {
  int saves = 0;
  List<QueuedEntry> entries = const [];

  @override
  Future<List<QueuedEntry>> load() async => entries;

  @override
  Future<void> save(List<QueuedEntry> value) async {
    saves++;
    entries = List.of(value);
  }
}

/// A policy the test drives by hand.
class _ManualFlushPolicy extends FlushPolicy {
  void trigger() => shouldFlush = true;
}

/// A sink whose delivery can be held open, so a flush can be caught in flight.
class _BlockingSink extends LiquidSink {
  final List<String> delivered = [];
  Completer<void>? gate;

  @override
  String get id => 'blocking';

  @override
  Future<void> deliver(LiquidMessage message) async {
    final gate = this.gate;
    if (gate != null) await gate.future;
    delivered.add(message.name ?? '');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('policies wake the engine instead of being polled', () {
    test('a policy raising shouldFlush drains without waiting on a poll',
        () async {
      final policy = _ManualFlushPolicy();
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          batchMode: true,
          flushOnBackground: false,
          flushPolicies: [policy],
        ),
      );
      await liquid.init();

      liquid.track('queued');
      await _settle(3);
      expect(fake.tracks, isEmpty, reason: 'no policy has fired yet');
      expect(liquid.pendingDeliveryCount, 1);

      policy.trigger();
      // Well under the 250ms the old implementation polled at.
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(fake.tracks.single.name, 'queued');
      expect(liquid.pendingDeliveryCount, 0);
      await liquid.dispose();
    });

    test('policies are detached on dispose', () async {
      final policy = _ManualFlushPolicy();
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          batchMode: true,
          flushOnBackground: false,
          flushPolicies: [policy],
        ),
      );
      await liquid.init();
      await liquid.dispose();

      // Must not reach a disposed engine.
      policy.trigger();
      await _settle(3);
      expect(fake.tracks, isEmpty);
    });
  });

  group('queue persistence is debounced', () {
    test('a burst of failures collapses into far fewer writes', () async {
      final store = _CountingStore();
      final failing = FakeSink(failTimes: 100);
      final liquid = Liquid(
        sinks: [failing],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: const Duration(hours: 1), // keep entries queued
          persistDebounce: const Duration(milliseconds: 50),
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      for (var i = 0; i < 20; i++) {
        liquid.track('event_$i');
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(liquid.pendingDeliveryCount, 20);
      expect(
        store.saves,
        lessThan(5),
        reason: '20 enqueues must not mean 20 whole-queue writes',
      );
      await liquid.dispose();
    });

    test('zero debounce restores write-through persistence', () async {
      final store = _CountingStore();
      final failing = FakeSink(failTimes: 100);
      final liquid = Liquid(
        sinks: [failing],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: const Duration(hours: 1),
          persistDebounce: Duration.zero,
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      for (var i = 0; i < 5; i++) {
        liquid.track('event_$i');
      }
      await _settle(10);

      expect(store.saves, greaterThanOrEqualTo(5));
      await liquid.dispose();
    });

    test('dispose writes through a pending debounce', () async {
      final store = _CountingStore();
      final failing = FakeSink(failTimes: 100);
      final liquid = Liquid(
        sinks: [failing],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: const Duration(hours: 1),
          persistDebounce: const Duration(seconds: 30), // never fires in-test
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      liquid.track('must_survive');
      await _settle(3);
      expect(store.saves, 0, reason: 'still inside the debounce window');

      await liquid.dispose();
      expect(store.saves, greaterThan(0));
      expect(store.entries.single.message.name, 'must_survive');
    });
  });

  group('flush is safe to call concurrently', () {
    test('a mid-flush call still drains what arrived after it started',
        () async {
      final sink = _BlockingSink();
      final liquid = Liquid(
        sinks: [sink],
        consent: ConsentPolicy.allowAll,
        delivery: const DeliveryOptions(
          batchMode: true,
          flushOnBackground: false,
          flushPolicies: [],
        ),
      );
      await liquid.init();

      liquid.track('first');
      await _settle(3);

      // Hold the first flush open.
      final gate = Completer<void>();
      sink.gate = gate;
      final firstFlush = liquid.flush();
      await _settle(3);

      // Queue more while that flush is stuck, then ask again.
      sink.gate = null;
      liquid.track('second');
      await _settle(3);
      final secondFlush = liquid.flush();

      gate.complete();
      await Future.wait([firstFlush, secondFlush]);

      expect(
        sink.delivered,
        containsAll(<String>['first', 'second']),
        reason: 'the second call must not be dropped as a no-op',
      );
      expect(liquid.pendingDeliveryCount, 0);
      await liquid.dispose();
    });

    test('events enqueued during a drain are not discarded', () async {
      // _drainQueue works from a snapshot and rebuilds the queue from it, so
      // anything arriving mid-drain has to be re-attached explicitly.
      final sink = _BlockingSink();
      final liquid = Liquid(
        sinks: [sink],
        consent: ConsentPolicy.allowAll,
        delivery: const DeliveryOptions(
          batchMode: true,
          flushOnBackground: false,
          flushPolicies: [],
        ),
      );
      await liquid.init();

      liquid.track('first');
      await _settle(3);

      final gate = Completer<void>();
      sink.gate = gate;
      final flushing = liquid.flush();
      await _settle(3);

      // Arrives while the drain is parked on the sink.
      sink.gate = null;
      liquid.track('during_drain');
      await _settle(3);

      gate.complete();
      await flushing;

      expect(
        liquid.pendingDeliveryCount + sink.delivered.length,
        2,
        reason: 'the mid-drain event must be delivered or still queued, '
            'never silently dropped',
      );
      await liquid.dispose();
    });
  });

  group('start() preserves entries queued before it ran', () {
    test('pre-start deliveries survive the store load', () async {
      final store = _CountingStore()
        ..entries = [
          QueuedEntry(
            id: 'stored',
            sinkId: 'fake',
            message: LiquidMessage(
              type: LiquidMessageType.track,
              name: 'from_store',
            ),
          ),
        ];
      final failing = FakeSink(failTimes: 100);
      final engine = DeliveryEngine(
        sinks: [failing],
        consent: ConsentController(ConsentPolicy.allowAll),
        options: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: const Duration(hours: 1),
        ),
        onError: (_, __, ___) {},
      );

      // Delivery before start(), as happens in release builds where the
      // `init()` assert in Liquid is stripped.
      await engine.deliver(
        LiquidMessage(type: LiquidMessageType.track, name: 'before_start'),
      );
      expect(engine.pendingCount, 1);

      await engine.start();

      // Both the stored entry and the early one must be present.
      expect(engine.pendingCount, 2);
      await engine.dispose();
      expect(
        store.entries.map((e) => e.message.name),
        containsAll(<String>['from_store', 'before_start']),
      );
    });
  });
}

Future<void> _settle([int ticks = 1]) async {
  for (var i = 0; i < ticks; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
