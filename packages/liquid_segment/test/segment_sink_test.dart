import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_segment/liquid_segment.dart';
import 'package:segment_analytics/event.dart';

/// Records what the sink asks Segment to do. `implements Analytics` makes the
/// compiler verify every override against the real SDK signature.
class _FakeAnalytics implements Analytics {
  final List<({String event, Map<String, dynamic>? properties})> tracks = [];
  final List<({String name, Map<String, dynamic>? properties})> screens = [];
  final List<({String? userId, UserTraits? traits})> identifies = [];
  final List<({String groupId, GroupTraits? traits})> groups = [];
  final List<String> aliases = [];
  int resets = 0;
  int flushes = 0;
  int cleanups = 0;

  @override
  Future<void> track(String event, {Map<String, dynamic>? properties}) async {
    tracks.add((event: event, properties: properties));
  }

  @override
  Future<void> screen(String name, {Map<String, dynamic>? properties}) async {
    screens.add((name: name, properties: properties));
  }

  @override
  Future<void> identify({String? userId, UserTraits? userTraits}) async {
    identifies.add((userId: userId, traits: userTraits));
  }

  @override
  Future<void> group(String groupId, {GroupTraits? groupTraits}) async {
    groups.add((groupId: groupId, traits: groupTraits));
  }

  @override
  Future<void> alias(String newUserId) async => aliases.add(newUserId);

  @override
  Future<void> reset({bool? resetAnonymousId}) async => resets++;

  @override
  Future<void> flush() async => flushes++;

  @override
  Future<void> cleanup() async => cleanups++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Liquid> _client(SegmentSink sink) async {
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
  late _FakeAnalytics fake;
  late SegmentSink sink;

  setUp(() {
    fake = _FakeAnalytics();
    sink = SegmentSink(analytics: fake);
  });

  test('track forwards mapped properties', () async {
    final liquid = await _client(sink);

    liquid.track('checkout_started', {
      'cart_value': 42.0,
      'dropped': null,
    });
    await liquid.flush();

    final event = fake.tracks.single;
    expect(event.event, 'checkout_started');
    expect(event.properties!['cart_value'], 42.0);
    expect(event.properties!.containsKey('dropped'), isFalse);

    await liquid.dispose();
  });

  test('an event with no properties passes null', () async {
    final liquid = await _client(sink);

    liquid.track('ping');
    await liquid.flush();

    expect(fake.tracks.single.properties, isNull);
    await liquid.dispose();
  });

  test('screen maps to screen, not track', () async {
    final liquid = await _client(sink);

    liquid.screen('Cart', {'items': 3});
    await liquid.flush();

    expect(fake.screens.single.name, 'Cart');
    expect(fake.tracks, isEmpty);
    await liquid.dispose();
  });

  test('identify peels reserved Spec keys onto typed fields', () async {
    final liquid = await _client(sink);

    liquid.identify('user_123', {'email': 'a@b.com', 'plan': 'pro'});
    await liquid.flush();

    final call = fake.identifies.single;
    expect(call.userId, 'user_123');
    expect(call.traits!.email, 'a@b.com',
        reason: 'reserved key -> typed field');
    expect(call.traits!.custom['plan'], 'pro');

    await liquid.dispose();
  });

  test('group forwards typed group traits', () async {
    final liquid = await _client(sink);

    liquid.group('acme_inc', {'name': 'Acme', 'seats': 40});
    await liquid.flush();

    final call = fake.groups.single;
    expect(call.groupId, 'acme_inc');
    expect(call.traits!.name, 'Acme');
    expect(call.traits!.custom['seats'], 40);

    await liquid.dispose();
  });

  test('an empty group id is skipped', () async {
    final liquid = await _client(sink);

    liquid.group('');
    await liquid.flush();

    expect(fake.groups, isEmpty);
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

  test('an injected client is not cleaned up on dispose', () async {
    final liquid = await _client(sink);
    await liquid.dispose();

    // The host owns an injected client's lifecycle, so the sink must not
    // tear it down underneath them.
    expect(fake.cleanups, 0);
  });
}
