// Regression tests for the 0.2.1 delivery-engine hardening.
import 'dart:async';
import 'dart:convert';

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

/// A store whose read fails, standing in for an unreadable file or a
/// host-supplied store with a bug in it.
class _ThrowingStore implements DeliveryStore {
  @override
  Future<List<QueuedEntry>> load() async =>
      throw StateError('store is unavailable');

  @override
  Future<void> save(List<QueuedEntry> entries) async {}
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

  group('an unreadable queue store cannot brick startup', () {
    // The store is untrusted input: a write can be truncated by a process kill
    // or a full disk, and a queue written by an older build can name an enum
    // value this build no longer has. Decoding runs inside Liquid.init(), so
    // throwing there would fail startup on every launch — permanently, since
    // nothing ever rewrites the bad blob.

    test('truncated JSON loads as an empty queue', () async {
      final store = JsonDeliveryStore(
        read: () => '[{"id":"e1","sinkId":"fake","mess',
        write: (_) {},
      );

      await expectLater(store.load(), completion(isEmpty));
    });

    test('an entry naming an unknown enum value is skipped, the rest survive',
        () async {
      final good = QueuedEntry(
        id: 'good',
        sinkId: 'fake',
        message: LiquidMessage(type: LiquidMessageType.track, name: 'kept'),
      ).toJson();
      final skewed = QueuedEntry(
        id: 'skewed',
        sinkId: 'fake',
        message: LiquidMessage(type: LiquidMessageType.track, name: 'lost'),
      ).toJson();
      // A category written by a build that had one this version does not.
      (skewed['message']! as Map<String, Object?>)['category'] = 'telepathy';

      final store = JsonDeliveryStore(
        read: () => jsonEncode([good, skewed]),
        write: (_) {},
      );

      final loaded = await store.load();
      expect(loaded.map((e) => e.message.name), ['kept']);
    });

    test('a store that throws still lets init() complete', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          store: _ThrowingStore(),
          flushOnBackground: false,
          flushPolicies: [],
        ),
      );

      await expectLater(liquid.init(), completes);

      // And the client is usable afterwards, not left half-initialized.
      liquid.track('after_bad_store');
      await _settle(3);
      expect(fake.tracks.single.name, 'after_bad_store');
      await liquid.dispose();
    });
  });

  group('revoking consent purges the queue without waiting for a drain', () {
    // Drain-time re-checking stops a revoked event from being *sent*, but a
    // queue that is never drained again — offline, or the app closed for good
    // — would keep it, on disk when a store is configured. Withdrawal has to
    // stop retention too.

    test('denying a category evicts queued entries and rewrites the store',
        () async {
      final store = _CountingStore();
      final liquid = Liquid(
        sinks: [FakeSink()],
        consent: const ConsentPolicy(
          defaults: {ConsentCategory.analytics: ConsentStatus.granted},
        ),
        delivery: DeliveryOptions(
          batchMode: true,
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
        ),
      );
      await liquid.init();

      liquid.track('sensitive');
      await _settle(3);
      expect(liquid.pendingDeliveryCount, 1);

      liquid.consent.deny(ConsentCategory.analytics);
      await _settle(5); // no flush() — the purge is what must clear it

      expect(liquid.pendingDeliveryCount, 0, reason: 'evicted from memory');
      expect(store.entries, isEmpty, reason: 'and from the store');
      await liquid.dispose();
    });

    test('an entry inside its backoff window is dropped on revocation',
        () async {
      // Regression: the drain returned not-yet-due entries to the queue before
      // looking at consent, so an entry waiting out its backoff survived a
      // revocation until it happened to come due.
      final liquid = Liquid(
        sinks: [FakeSink(failTimes: 1)],
        consent: const ConsentPolicy(
          defaults: {ConsentCategory.analytics: ConsentStatus.granted},
        ),
        delivery: const DeliveryOptions(
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration(hours: 1), // never due during the test
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      liquid.track('sensitive');
      await _settle(3);
      expect(liquid.pendingDeliveryCount, 1, reason: 'queued, not yet due');

      liquid.consent.deny(ConsentCategory.analytics);
      await _settle(5);

      expect(liquid.pendingDeliveryCount, 0);
      await liquid.dispose();
    });

    test('an undecided category is held by the purge, not dropped', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: const ConsentPolicy(
          defaults: {ConsentCategory.analytics: ConsentStatus.granted},
        ),
        delivery: const DeliveryOptions(
          batchMode: true,
          flushOnBackground: false,
          flushPolicies: [],
        ),
      );
      await liquid.init();

      liquid.track('queued_while_granted');
      await _settle(3);
      expect(liquid.pendingDeliveryCount, 1);

      // Back to undecided rather than denied: hold, do not discard.
      liquid.consent.reset();
      await _settle(5);
      expect(liquid.pendingDeliveryCount, 1, reason: 'held pending a decision');

      liquid.consent.grant(ConsentCategory.analytics);
      await liquid.flush();
      expect(fake.tracks.single.name, 'queued_while_granted');
      await liquid.dispose();
    });
  });
}

Future<void> _settle([int ticks = 1]) async {
  for (var i = 0; i < ticks; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
