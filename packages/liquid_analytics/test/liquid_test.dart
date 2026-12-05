import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

/// Example of a strongly-typed event with no code generation.
class CheckoutStarted extends LiquidEvent {
  const CheckoutStarted({required this.cartValue});
  final double cartValue;

  @override
  String get name => 'checkout_started';

  @override
  Map<String, Object?> get properties => {'cart_value': cartValue};
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('fan-out', () {
    test('an event reaches every capable sink', () async {
      final a = FakeSink(id: 'a');
      final b = FakeSink(id: 'b');
      final liquid = Liquid(sinks: [a, b], consent: ConsentPolicy.allowAll);
      await liquid.init();

      liquid.track('tapped_buy', {'sku': 'X1'});
      await _settle();

      expect(a.tracks.single.name, 'tapped_buy');
      expect(b.tracks.single.properties['sku'], 'X1');
    });

    test('typed events are logged with their properties', () async {
      final fake = FakeSink();
      final liquid = Liquid(sinks: [fake], consent: ConsentPolicy.allowAll);
      await liquid.init();

      liquid.log(const CheckoutStarted(cartValue: 42));
      await _settle();

      expect(fake.tracks.single.name, 'checkout_started');
      expect(fake.tracks.single.properties['cart_value'], 42);
    });

    test('sinks only receive message types they can handle', () async {
      final trackOnly =
          FakeSink(id: 'track_only', capabilities: {LiquidCapability.track});
      final liquid =
          Liquid(sinks: [trackOnly], consent: ConsentPolicy.allowAll);
      await liquid.init();

      liquid.screen('Home');
      liquid.track('tap');
      await _settle();

      expect(trackOnly.screens, isEmpty);
      expect(trackOnly.tracks, hasLength(1));
    });
  });

  group('consent gate (opt-in)', () {
    test('nothing is delivered until consent is granted', () async {
      final fake = FakeSink();
      final liquid = Liquid(sinks: [fake]); // default: requireOptIn = true
      await liquid.init();

      liquid.track('before_consent');
      await _settle();
      expect(fake.messages, isEmpty);
      expect(liquid.bufferedCount, 1);
    });

    test('buffered events replay when consent is granted', () async {
      final fake = FakeSink();
      final liquid = Liquid(sinks: [fake]);
      await liquid.init();

      liquid.track('e1');
      liquid.track('e2');
      await _settle();
      expect(fake.messages, isEmpty);

      liquid.consent.grant(ConsentCategory.analytics);
      await _settle();

      expect(fake.tracks.map((m) => m.name), ['e1', 'e2']);
      expect(liquid.bufferedCount, 0);
    });

    test('denied consent drops events and does not buffer', () async {
      final fake = FakeSink();
      final liquid = Liquid(sinks: [fake]);
      await liquid.init();

      liquid.consent.deny(ConsentCategory.analytics);
      liquid.track('nope');
      await _settle();

      expect(fake.messages, isEmpty);
      expect(liquid.bufferedCount, 0);
    });

    test('necessary events are always delivered', () async {
      final fake = FakeSink();
      final liquid = Liquid(sinks: [fake]);
      await liquid.init();

      await liquid.reset(); // reset is a necessary message
      expect(fake.messages.single.type, LiquidMessageType.reset);
    });
  });

  group('consent category → sink map', () {
    test('only mapped sinks receive a category', () async {
      final firebase = FakeSink(id: 'firebase');
      final mixpanel = FakeSink(id: 'mixpanel');
      final liquid = Liquid(
        sinks: [firebase, mixpanel],
        consent: const ConsentPolicy(
          requireOptIn: false,
          map: {
            ConsentCategory.marketing: ['mixpanel'],
          },
        ),
      );
      await liquid.init();

      liquid.log(const _MarketingPing());
      await _settle();

      expect(mixpanel.tracks, hasLength(1));
      expect(firebase.tracks, isEmpty);
    });

    test('a non-empty map is an allowlist: unmapped categories reach no sink',
        () async {
      final firebase = FakeSink(id: 'firebase');
      final mixpanel = FakeSink(id: 'mixpanel');
      final liquid = Liquid(
        sinks: [firebase, mixpanel],
        consent: const ConsentPolicy(
          requireOptIn: false,
          map: {
            // `marketing` is deliberately not mapped.
            ConsentCategory.analytics: ['firebase'],
          },
        ),
      );
      await liquid.init();

      liquid.track('page_view'); // analytics -> firebase only
      liquid.log(const _MarketingPing()); // unmapped -> nowhere
      await liquid.flush();

      expect(firebase.tracks.map((m) => m.name), ['page_view']);
      expect(mixpanel.tracks, isEmpty);
      await liquid.dispose();
    });

    test('an empty map leaves routing off and every sink is eligible',
        () async {
      final a = FakeSink(id: 'a');
      final b = FakeSink(id: 'b');
      final liquid = Liquid(sinks: [a, b], consent: ConsentPolicy.allowAll);
      await liquid.init();

      liquid.log(const _MarketingPing());
      await liquid.flush();

      expect(a.tracks, hasLength(1));
      expect(b.tracks, hasLength(1));
      await liquid.dispose();
    });

    test('necessary messages ignore the allowlist', () async {
      final fake = FakeSink(id: 'unmapped_sink');
      final liquid = Liquid(
        sinks: [fake],
        consent: const ConsentPolicy(
          requireOptIn: false,
          map: {
            ConsentCategory.analytics: ['someone_else'],
          },
        ),
      );
      await liquid.init();

      await liquid.reset(); // necessary category
      expect(fake.messages.single.type, LiquidMessageType.reset);
      await liquid.dispose();
    });
  });

  group('ordering', () {
    // Regression: _emit fired each message into the pipeline without waiting
    // for the previous one, so any middleware that returned a real Future let
    // later events overtake earlier ones and reach the sinks out of order.

    test('async middleware preserves emission order', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        middleware: [_SlowFirst()],
      );
      await liquid.init();

      liquid.track('first');
      liquid.track('second');
      liquid.track('third');
      await liquid.flush();

      expect(fake.tracks.map((m) => m.name), ['first', 'second', 'third']);
      await liquid.dispose();
    });

    test('a slow sink does not reorder events', () async {
      final slow = _SlowSink();
      final liquid = Liquid(sinks: [slow], consent: ConsentPolicy.allowAll);
      await liquid.init();

      for (var i = 0; i < 5; i++) {
        liquid.track('e$i');
      }
      await liquid.flush();

      expect(slow.seen, ['e0', 'e1', 'e2', 'e3', 'e4']);
      await liquid.dispose();
    });

    test('consent replay preserves order', () async {
      final fake = FakeSink();
      final liquid = Liquid(sinks: [fake], middleware: [_SlowFirst()]);
      await liquid.init();

      liquid.track('a');
      liquid.track('b');
      liquid.track('c');
      await _settle();
      expect(fake.messages, isEmpty);

      liquid.consent.grant(ConsentCategory.analytics);
      await liquid.flush();

      expect(fake.tracks.map((m) => m.name), ['a', 'b', 'c']);
      await liquid.dispose();
    });

    test('a throwing middleware does not poison later events', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        middleware: [_ThrowOnce()],
      );
      await liquid.init();

      liquid.track('boom');
      liquid.track('after');
      await liquid.flush();

      expect(fake.tracks.map((m) => m.name), ['after']);
      await liquid.dispose();
    });
  });

  group('middleware', () {
    test('PiiRedactor scrubs configured fields', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        middleware: [
          PiiRedactor(fields: {'email'})
        ],
      );
      await liquid.init();

      liquid.track('signup', {'email': 'a@b.com', 'plan': 'pro'});
      await _settle();

      expect(fake.tracks.single.properties['email'], '[redacted]');
      expect(fake.tracks.single.properties['plan'], 'pro');
    });

    test('PiiRedactor scrubs context, which is persisted to the queue',
        () async {
      // No bundled sink forwards context, but it is serialized into the
      // delivery queue — so an unscrubbed value is written to whatever store
      // the app configured, and a custom sink forwarding context would leak.
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        context: const {'email': 'a@b.com', 'app_version': '1.0.0'},
        middleware: [
          PiiRedactor(fields: {'email'})
        ],
      );
      await liquid.init();

      liquid.track('opened');
      await _settle();

      final message = fake.tracks.single;
      expect(message.context['email'], '[redacted]');
      expect(message.context['app_version'], '1.0.0');
      expect(
        message.toJson()['context'],
        containsPair('email', '[redacted]'),
        reason: 'the redacted form is what reaches the store',
      );
    });

    test('PiiRedactor reaches nested maps and lists', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        middleware: [
          PiiRedactor(fields: {'email', 'phone'})
        ],
      );
      await liquid.init();

      liquid.track('signup', {
        'plan': 'pro',
        'user': {
          'email': 'a@b.com',
          'nested': {'phone': '+123', 'city': 'Jakarta'},
        },
        'contacts': [
          {'email': 'c@d.com', 'name': 'Dana'},
          {'name': 'Sam'},
        ],
      });
      await liquid.flush();

      final props = fake.tracks.single.properties;
      final user = props['user']! as Map<String, Object?>;
      final nested = user['nested']! as Map<String, Object?>;
      final contacts = props['contacts']! as List<Object?>;

      expect(props['plan'], 'pro');
      expect(user['email'], '[redacted]');
      expect(nested['phone'], '[redacted]');
      expect(nested['city'], 'Jakarta', reason: 'untouched keys survive');
      expect((contacts.first! as Map)['email'], '[redacted]');
      expect((contacts.first! as Map)['name'], 'Dana');
      expect((contacts.last! as Map)['name'], 'Sam');

      await liquid.dispose();
    });

    test('PiiRedactor also scrubs identify traits at depth', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        middleware: [
          PiiRedactor(fields: {'email'})
        ],
      );
      await liquid.init();

      liquid.identify('u1', {
        'profile': {'email': 'a@b.com', 'plan': 'pro'},
      });
      await liquid.flush();

      final traits = fake.messages.single.traits;
      final profile = traits['profile']! as Map<String, Object?>;
      expect(profile['email'], '[redacted]');
      expect(profile['plan'], 'pro');

      await liquid.dispose();
    });

    test('returning null drops the event', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        middleware: [_DropAll()],
      );
      await liquid.init();

      liquid.track('gone');
      await _settle();
      expect(fake.messages, isEmpty);
    });

    test('GlobalContext is merged into messages', () async {
      final fake = FakeSink();
      final liquid = Liquid(
        sinks: [fake],
        consent: ConsentPolicy.allowAll,
        middleware: [
          GlobalContext({'env': 'test'})
        ],
      );
      await liquid.init();

      liquid.track('x');
      await _settle();
      expect(fake.tracks.single.context['env'], 'test');
    });
  });

  group('DebugSink keeps event data out of release logs', () {
    // Platform logs are readable outside the app, and messages carry whatever
    // the caller attached — so the default is silence in release builds.

    test('logs by default outside release builds', () async {
      final lines = <String>[];
      final sink = DebugSink(printer: lines.add);
      expect(sink.enabled, isTrue, reason: 'tests do not run in release mode');

      await sink.deliver(
        LiquidMessage(type: LiquidMessageType.track, name: 'tapped_buy'),
      );
      expect(lines.single, contains('tapped_buy'));
    });

    test('logs nothing when disabled, as it is in a release build', () async {
      final lines = <String>[];
      final sink = DebugSink(printer: lines.add, enabled: false);

      await sink.deliver(
        LiquidMessage(
          type: LiquidMessageType.track,
          name: 'signup',
          properties: const {'email': 'a@b.com'},
        ),
      );
      expect(lines, isEmpty);
    });
  });

  group('session replay category', () {
    test('is opt-in on its own: granting analytics does not grant it', () {
      final consent = ConsentController(const ConsentPolicy());

      expect(
        consent.decisionFor(ConsentCategory.sessionReplay),
        ConsentStatus.unknown,
      );

      consent.grant(ConsentCategory.analytics);
      expect(
        consent.statusOf(ConsentCategory.sessionReplay),
        ConsentStatus.unknown,
      );

      consent.grant(ConsentCategory.sessionReplay);
      expect(
        consent.decisionFor(ConsentCategory.sessionReplay),
        ConsentStatus.granted,
      );
    });

    test('grantAll and denyAll include it', () {
      final consent = ConsentController(const ConsentPolicy())..grantAll();
      expect(
        consent.statusOf(ConsentCategory.sessionReplay),
        ConsentStatus.granted,
      );

      consent.denyAll();
      expect(
        consent.statusOf(ConsentCategory.sessionReplay),
        ConsentStatus.denied,
      );
    });

    test('its messages wait for their own grant and reach only mapped sinks',
        () async {
      final firebase = FakeSink(id: 'firebase');
      final clarity = FakeSink(id: 'clarity');
      final liquid = Liquid(
        sinks: [firebase, clarity],
        consent: const ConsentPolicy(
          map: {
            ConsentCategory.analytics: ['firebase'],
            ConsentCategory.sessionReplay: ['clarity'],
          },
        ),
      );
      await liquid.init();

      liquid.log(const _ReplayMarker());
      liquid.consent.grant(ConsentCategory.analytics);
      await liquid.flush();
      expect(clarity.messages, isEmpty, reason: 'analytics is not replay');
      expect(liquid.bufferedCount, 1);

      liquid.consent.grant(ConsentCategory.sessionReplay);
      await liquid.flush();
      expect(clarity.tracks.map((m) => m.name), ['replay_marker']);
      expect(firebase.messages, isEmpty);
      await liquid.dispose();
    });

    test('an existing map without a sessionReplay entry fails closed',
        () async {
      // An app upgrading from 0.2.x has a map with no entry for the new
      // category. Its messages must go nowhere rather than to every sink.
      final firebase = FakeSink(id: 'firebase');
      final liquid = Liquid(
        sinks: [firebase],
        consent: const ConsentPolicy(
          requireOptIn: false,
          map: {
            ConsentCategory.analytics: ['firebase'],
          },
        ),
      );
      await liquid.init();

      liquid.log(const _ReplayMarker());
      await liquid.flush();

      expect(firebase.messages, isEmpty);
      await liquid.dispose();
    });
  });
}

class _ReplayMarker extends LiquidEvent {
  const _ReplayMarker();
  @override
  String get name => 'replay_marker';
  @override
  ConsentCategory get category => ConsentCategory.sessionReplay;
}

class _MarketingPing extends LiquidEvent {
  const _MarketingPing();
  @override
  String get name => 'marketing_ping';
  @override
  ConsentCategory get category => ConsentCategory.marketing;
}

class _DropAll implements LiquidMiddleware {
  @override
  LiquidMessage? apply(LiquidMessage message) => null;
}

/// Stalls only the first message, so a broken pipeline reorders it to last.
class _SlowFirst implements LiquidMiddleware {
  bool _first = true;

  @override
  Future<LiquidMessage?> apply(LiquidMessage message) async {
    if (_first) {
      _first = false;
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    return message;
  }
}

/// Delivers with a decreasing delay, so a concurrent pipeline inverts the order.
class _SlowSink extends LiquidSink {
  final List<String> seen = [];
  int _delay = 25;

  @override
  String get id => 'slow';

  @override
  Future<void> deliver(LiquidMessage message) async {
    await Future<void>.delayed(Duration(milliseconds: _delay));
    if (_delay > 0) _delay -= 5;
    seen.add(message.name ?? '');
  }
}

class _ThrowOnce implements LiquidMiddleware {
  bool _thrown = false;

  @override
  LiquidMessage apply(LiquidMessage message) {
    if (!_thrown) {
      _thrown = true;
      throw StateError('middleware exploded');
    }
    return message;
  }
}
