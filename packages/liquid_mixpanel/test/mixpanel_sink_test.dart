import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_mixpanel/liquid_mixpanel.dart';
import 'package:mixpanel_flutter/mixpanel_flutter.dart';

/// Records People profile writes.
class _FakePeople implements People {
  final Map<String, dynamic> props = {};

  @override
  void set(String prop, dynamic to) => props[prop] = to;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records Group profile writes.
class _FakeGroup implements MixpanelGroup {
  final Map<String, String> props = {};

  @override
  void set(String prop, String to) => props[prop] = to;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records what the sink asks Mixpanel to do. `implements Mixpanel` makes the
/// compiler verify every override against the real SDK signature.
class _FakeMixpanel implements Mixpanel {
  final List<({String name, Map<String, dynamic>? properties})> events = [];
  final List<String> identified = [];
  final List<({String key, dynamic id})> setGroups = [];
  final List<({String alias, String distinctId})> aliases = [];
  final people = _FakePeople();
  final group = _FakeGroup();
  int resets = 0;
  int flushes = 0;
  bool? optedIn;
  String distinctId = 'anon_1';

  @override
  Future<void> track(String eventName,
      {Map<String, dynamic>? properties}) async {
    events.add((name: eventName, properties: properties));
  }

  @override
  Future<void> identify(String distinctId) async => identified.add(distinctId);

  @override
  People getPeople() => people;

  @override
  void setGroup(String groupKey, dynamic groupID) =>
      setGroups.add((key: groupKey, id: groupID));

  @override
  MixpanelGroup getGroup(String groupKey, dynamic groupID) => group;

  @override
  void alias(String alias, String distinctId) =>
      aliases.add((alias: alias, distinctId: distinctId));

  @override
  Future<String> getDistinctId() async => distinctId;

  @override
  Future<void> reset() async => resets++;

  @override
  Future<void> flush() async => flushes++;

  @override
  void optInTracking() => optedIn = true;

  @override
  void optOutTracking() => optedIn = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Liquid> _client(MixpanelSink sink) async {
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
  late _FakeMixpanel fake;
  late MixpanelSink sink;

  setUp(() {
    fake = _FakeMixpanel();
    sink = MixpanelSink(mixpanel: fake);
  });

  test('track forwards nested properties intact', () async {
    final liquid = await _client(sink);

    liquid.track('checkout_started', {
      'cart_value': 42.0,
      'items': ['sku_1'],
      'dropped': null,
    });
    await liquid.flush();

    final event = fake.events.single;
    expect(event.name, 'checkout_started');
    expect(event.properties!['cart_value'], 42.0);
    expect(event.properties!['items'], ['sku_1']);
    expect(event.properties!.containsKey('dropped'), isFalse);

    await liquid.dispose();
  });

  test('screen becomes a track event carrying the screen name', () async {
    final liquid = await _client(sink);

    liquid.screen('Cart');
    await liquid.flush();

    final event = fake.events.single;
    expect(event.name, 'Screen Viewed');
    expect(event.properties!['screen_name'], 'Cart');

    await liquid.dispose();
  });

  test('screen event and property names are configurable', () async {
    final custom = MixpanelSink(
      mixpanel: fake,
      screenEventName: 'Page View',
      screenNameProperty: 'page',
    );
    final liquid = await _client(custom);

    liquid.screen('Cart');
    await liquid.flush();

    expect(fake.events.single.name, 'Page View');
    expect(fake.events.single.properties!['page'], 'Cart');

    await liquid.dispose();
  });

  test('identify sets the distinct id and People properties', () async {
    final liquid = await _client(sink);

    liquid.identify('user_123', {'plan': 'pro'});
    await liquid.flush();

    expect(fake.identified, ['user_123']);
    expect(fake.people.props['plan'], 'pro');

    await liquid.dispose();
  });

  test('group sets the group and coerces trait values to String', () async {
    final liquid = await _client(sink);

    liquid.group('acme_inc', {'seats': 40});
    await liquid.flush();

    expect(fake.setGroups.single.key, 'company');
    expect(fake.setGroups.single.id, 'acme_inc');
    // MixpanelGroup.set only accepts String values.
    expect(fake.group.props['seats'], '40');

    await liquid.dispose();
  });

  test('alias pairs the new id with the current distinct id', () async {
    final liquid = await _client(sink);

    liquid.alias('user_123');
    await liquid.flush();

    expect(fake.aliases.single.alias, 'user_123');
    expect(fake.aliases.single.distinctId, 'anon_1');

    await liquid.dispose();
  });

  test('alias is skipped when Mixpanel has no distinct id yet', () async {
    fake.distinctId = '';
    final liquid = await _client(sink);

    liquid.alias('user_123');
    await liquid.flush();

    expect(fake.aliases, isEmpty);
    await liquid.dispose();
  });

  test('reset clears Mixpanel state', () async {
    final liquid = await _client(sink);

    await liquid.reset();
    await liquid.flush();

    expect(fake.resets, 1);
    await liquid.dispose();
  });

  test('applyConsent drives opt-in / opt-out', () async {
    await sink.init();

    sink.applyConsent(granted: true);
    expect(fake.optedIn, isTrue);

    sink.applyConsent(granted: false);
    expect(fake.optedIn, isFalse);
  });
}
