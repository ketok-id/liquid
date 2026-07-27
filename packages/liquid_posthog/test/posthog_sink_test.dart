import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_posthog/liquid_posthog.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// Records what the sink asks PostHog to do. `implements Posthog` makes the
/// compiler verify every override against the real SDK signature.
class _FakePosthog implements Posthog {
  final List<({String eventName, Map<String, Object>? properties})> captures =
      [];
  final List<({String screenName, Map<String, Object>? properties})> screens =
      [];
  final List<({String userId, Map<String, Object>? properties})> identifies =
      [];
  final List<({String type, String key, Map<String, Object>? properties})>
      groups = [];
  final List<String> aliases = [];
  int resets = 0;
  int flushes = 0;

  @override
  Future<void> capture({
    required String eventName,
    Map<String, Object>? properties,
    Map<String, Object>? userProperties,
    Map<String, Object>? userPropertiesSetOnce,
  }) async {
    captures.add((eventName: eventName, properties: properties));
  }

  @override
  Future<void> screen({
    required String screenName,
    Map<String, Object>? properties,
  }) async {
    screens.add((screenName: screenName, properties: properties));
  }

  @override
  Future<void> identify({
    required String userId,
    Map<String, Object>? userProperties,
    Map<String, Object>? userPropertiesSetOnce,
  }) async {
    identifies.add((userId: userId, properties: userProperties));
  }

  @override
  Future<void> group({
    required String groupType,
    required String groupKey,
    Map<String, Object>? groupProperties,
  }) async {
    groups.add((
      type: groupType,
      key: groupKey,
      properties: groupProperties,
    ));
  }

  @override
  Future<void> alias({required String alias}) async => aliases.add(alias);

  @override
  Future<void> reset() async => resets++;

  @override
  Future<void> flush() async => flushes++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Liquid> _client(PostHogSink sink) async {
  final liquid = Liquid(
    sinks: [sink],
    consent: ConsentPolicy.allowAll,
    delivery: const DeliveryOptions(
      flushOnBackground: false,
      flushPolicies: [],
      retryInterval: Duration(hours: 1),
    ),
  );
  await liquid.init();
  return liquid;
}

void main() {
  late _FakePosthog fake;
  late PostHogSink sink;

  setUp(() {
    fake = _FakePosthog();
    // No apiKey: init() must not try to configure an already-built instance.
    sink = PostHogSink(posthog: fake);
  });

  test('track captures the event with nested properties intact', () async {
    final liquid = await _client(sink);

    liquid.track('checkout_started', {
      'cart_value': 42.0,
      'items': ['sku_1', 'sku_2'],
      'meta': {'source': 'push'},
      'dropped': null, // nulls are removed for PostHog's non-nullable API
    });
    await liquid.flush();

    final capture = fake.captures.single;
    expect(capture.eventName, 'checkout_started');
    expect(capture.properties!['cart_value'], 42.0);
    expect(capture.properties!['items'], ['sku_1', 'sku_2']);
    expect(capture.properties!['meta'], {'source': 'push'});
    expect(capture.properties!.containsKey('dropped'), isFalse);

    await liquid.dispose();
  });

  test('an event with no properties passes null rather than an empty map',
      () async {
    final liquid = await _client(sink);

    liquid.track('ping');
    await liquid.flush();

    expect(fake.captures.single.properties, isNull);
    await liquid.dispose();
  });

  test('screen maps to screen, not capture', () async {
    final liquid = await _client(sink);

    liquid.screen('Cart', {'items': 3});
    await liquid.flush();

    expect(fake.screens.single.screenName, 'Cart');
    expect(fake.captures, isEmpty);
    await liquid.dispose();
  });

  test('identify forwards traits as user properties', () async {
    final liquid = await _client(sink);

    liquid.identify('user_123', {'plan': 'pro'});
    await liquid.flush();

    expect(fake.identifies.single.userId, 'user_123');
    expect(fake.identifies.single.properties, {'plan': 'pro'});
    await liquid.dispose();
  });

  test('group uses defaultGroupType as the type and the id as the key',
      () async {
    final custom = PostHogSink(posthog: fake, defaultGroupType: 'organization');
    final liquid = await _client(custom);

    liquid.group('acme_inc', {'seats': 40});
    await liquid.flush();

    final group = fake.groups.single;
    expect(group.type, 'organization');
    expect(group.key, 'acme_inc');
    expect(group.properties, {'seats': 40});
    await liquid.dispose();
  });

  test('alias and reset map 1:1', () async {
    final liquid = await _client(sink);

    liquid.alias('user_123');
    await liquid.flush();
    expect(fake.aliases, ['user_123']);

    await liquid.reset();
    await liquid.flush();
    expect(fake.resets, 1);

    await liquid.dispose();
  });

  test('flush reaches the PostHog client', () async {
    final liquid = await _client(sink);

    liquid.track('x');
    await liquid.flush();

    expect(fake.flushes, greaterThan(0));
    await liquid.dispose();
  });
}
