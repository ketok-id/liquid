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
