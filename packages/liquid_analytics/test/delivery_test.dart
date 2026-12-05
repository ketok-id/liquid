import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

Future<void> _settle([int ticks = 1]) async {
  for (var i = 0; i < ticks; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('retry on sink failure', () {
    test('failed deliver is queued and retried on flush', () async {
      final fake = FakeSink(failTimes: 1);
      final errors = <Object>[];
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        delivery: const DeliveryOptions(
          flushOnBackground: false,
          // No timer polling noise in the test.
          flushPolicies: [],
          retryInterval: Duration(hours: 1),
          initialBackoff: Duration.zero,
        ),
        onError: (e, _, __) => errors.add(e),
      );
      await liquid.init();

      liquid.track('retry_me');
      await _settle(3);

      expect(fake.messages, isEmpty);
      expect(liquid.pendingDeliveryCount, 1);
      expect(errors, isNotEmpty);

      await liquid.flush();
      expect(fake.tracks.single.name, 'retry_me');
      expect(liquid.pendingDeliveryCount, 0);
      await liquid.dispose();
    });

    test('drops after maxAttempts', () async {
      final fake = FakeSink(failTimes: 100);
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        delivery: const DeliveryOptions(
          flushOnBackground: false,
          flushPolicies: [],
          maxAttempts: 2,
          initialBackoff: Duration.zero,
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      liquid.track('doomed');
      await _settle(3);
      expect(liquid.pendingDeliveryCount, 1);

      await liquid.flush(); // attempt 2 fails -> drop
      expect(liquid.pendingDeliveryCount, 0);
      expect(fake.messages, isEmpty);
      await liquid.dispose();
    });
  });

  group('batch mode + flush policies', () {
    test('CountFlushPolicy drains after N events', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          batchMode: true,
          flushOnBackground: false,
          flushPolicies: [CountFlushPolicy(3)],
        ),
      );
      await liquid.init();

      liquid.track('a');
      liquid.track('b');
      await _settle(3);
      expect(fake.messages, isEmpty);
      expect(liquid.pendingDeliveryCount, 2);

      liquid.track('c');
      await _settle(3);
      expect(fake.tracks.map((m) => m.name), ['a', 'b', 'c']);
      expect(liquid.pendingDeliveryCount, 0);
      await liquid.dispose();
    });

    test('manual flush drains batch queue', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          batchMode: true,
          flushOnBackground: false,
          flushPolicies: [CountFlushPolicy(100)],
        ),
      );
      await liquid.init();

      liquid.track('x');
      await _settle(2);
      expect(fake.messages, isEmpty);

      await liquid.flush();
      expect(fake.tracks.single.name, 'x');
      expect(fake.flushed, isTrue);
      await liquid.dispose();
    });
  });

  group('persistence', () {
    test('JsonDeliveryStore round-trips queue entries', () async {
      String? blob;
      final store = JsonDeliveryStore(
        read: () => blob,
        write: (json) => blob = json,
      );

      final message = LiquidMessage(
        type: LiquidMessageType.track,
        name: 'persisted',
        properties: {'n': 1},
      );
      final entry = QueuedEntry(
        id: '1',
        sinkId: 'fake',
        message: message,
        attempts: 2,
      );
      await store.save([entry]);

      final loaded = await store.load();
      expect(loaded, hasLength(1));
      expect(loaded.single.sinkId, 'fake');
      expect(loaded.single.attempts, 2);
      expect(loaded.single.message.name, 'persisted');
      expect(loaded.single.message.properties['n'], 1);
    });

    test('engine reloads pending entries from store on start', () async {
      String? blob;
      final store = JsonDeliveryStore(
        read: () => blob,
        write: (json) => blob = json,
      );

      final fail = FakeSink(id: 'a', failTimes: 1);
      final liquid1 = Liquid(
        sinks: [fail],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration.zero,
        ),
        onError: (_, __, ___) {},
      );
      await liquid1.init();
      liquid1.track('survives');
      await _settle(3);
      expect(liquid1.pendingDeliveryCount, 1);
      await liquid1.dispose();

      final ok = FakeSink(id: 'a');
      final liquid2 = Liquid(
        sinks: [ok],
        consent: ConsentPolicy.allowAll,
        delivery: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration.zero,
        ),
      );
      await liquid2.init();
      expect(liquid2.pendingDeliveryCount, 1);
      await liquid2.flush();
      expect(ok.tracks.single.name, 'survives');
      await liquid2.dispose();
    });
  });

  group('consent is re-checked when the queue drains', () {
    // Regression: consent was only evaluated when a message was emitted and
    // when it was enqueued, never when the queue drained. A revocation that
    // arrived while an event sat in the queue was ignored and the event
    // shipped anyway — including across a restart, since the queue persists.

    test('revoking consent drops an entry waiting for retry', () async {
      final fake = FakeSink(failTimes: 1); // first attempt fails -> queued
      final liquid = Liquid(
        sinks: [fake],
        consent: const ConsentPolicy(
          defaults: {ConsentCategory.analytics: ConsentStatus.granted},
        ),
        delivery: const DeliveryOptions(
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration.zero,
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      liquid.track('sensitive');
      await _settle(3);
      expect(liquid.pendingDeliveryCount, 1, reason: 'queued for retry');

      liquid.consent.deny(ConsentCategory.analytics);
      await liquid.flush();

      expect(fake.messages, isEmpty);
      expect(liquid.pendingDeliveryCount, 0, reason: 'dropped, not held');
      await liquid.dispose();
    });

    test('revoking consent drops batched entries', () async {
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

      liquid.consent.deny(ConsentCategory.analytics);
      await liquid.flush();

      expect(fake.messages, isEmpty);
      expect(liquid.pendingDeliveryCount, 0);
      await liquid.dispose();
    });

    test('a revoked grant is not honoured after a restart', () async {
      String? blob;
      final store = JsonDeliveryStore(
        read: () => blob,
        write: (json) => blob = json,
      );
      const granted = ConsentPolicy(
        defaults: {ConsentCategory.analytics: ConsentStatus.granted},
      );

      final failing = FakeSink(id: 'a', failTimes: 1);
      final first = Liquid(
        sinks: [failing],
        consent: granted,
        delivery: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration.zero,
        ),
        onError: (_, __, ___) {},
      );
      await first.init();
      first.track('sensitive');
      await _settle(3);
      expect(first.pendingDeliveryCount, 1);
      await first.dispose();

      // Next launch, with the user's revocation restored from storage.
      final ok = FakeSink(id: 'a');
      final second = Liquid(
        sinks: [ok],
        consent: const ConsentPolicy(
          defaults: {ConsentCategory.analytics: ConsentStatus.denied},
        ),
        delivery: DeliveryOptions(
          store: store,
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration.zero,
        ),
      );
      await second.init();
      expect(second.pendingDeliveryCount, 1, reason: 'reloaded from store');

      await second.flush();
      expect(ok.messages, isEmpty);
      await second.dispose();
    });

    test('an undecided category is held, not dropped, and replays', () async {
      final fake = FakeSink(failTimes: 1);
      final liquid = Liquid(
        sinks: [fake],
        consent: const ConsentPolicy(
          defaults: {ConsentCategory.analytics: ConsentStatus.granted},
        ),
        delivery: const DeliveryOptions(
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration.zero,
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      liquid.track('held');
      await _settle(3);
      expect(liquid.pendingDeliveryCount, 1);

      liquid.consent.reset(); // back to unknown
      await liquid.flush();
      expect(fake.messages, isEmpty, reason: 'undecided must not send');
      expect(liquid.pendingDeliveryCount, 1, reason: 'held for a decision');

      liquid.consent.grant(ConsentCategory.analytics);
      await liquid.flush();
      expect(fake.tracks.single.name, 'held');
      await liquid.dispose();
    });

    test('necessary messages still drain while consent is unknown', () async {
      final fake = FakeSink(failTimes: 1);
      final liquid = Liquid(
        sinks: [fake],
        delivery: const DeliveryOptions(
          flushOnBackground: false,
          flushPolicies: [],
          initialBackoff: Duration.zero,
        ),
        onError: (_, __, ___) {},
      );
      await liquid.init();

      await liquid.reset(); // necessary category; first attempt fails
      await _settle(3);
      expect(liquid.pendingDeliveryCount, 1);

      await liquid.flush();
      expect(fake.messages.single.type, LiquidMessageType.reset);
      await liquid.dispose();
    });
  });

  group('message json', () {
    test('LiquidMessage round-trips', () {
      final original = LiquidMessage(
        type: LiquidMessageType.identify,
        name: 'u1',
        userId: 'u1',
        traits: {'plan': 'pro'},
        properties: const {},
        context: {'env': 'test'},
        category: ConsentCategory.analytics,
        timestamp: DateTime.utc(2026, 7, 24),
      );
      final restored = LiquidMessage.fromJson(original.toJson());
      expect(restored.type, original.type);
      expect(restored.name, original.name);
      expect(restored.userId, original.userId);
      expect(restored.traits['plan'], 'pro');
      expect(restored.context['env'], 'test');
      expect(restored.category, ConsentCategory.analytics);
      expect(restored.timestamp, DateTime.utc(2026, 7, 24));
    });

    test('every consent category survives a round-trip', () {
      // The queue persists category by name, so a new category has to decode.
      for (final category in ConsentCategory.values) {
        final message = LiquidMessage(
          type: LiquidMessageType.track,
          name: 'e',
          category: category,
        );
        expect(LiquidMessage.fromJson(message.toJson()).category, category);
      }
    });
  });
}
