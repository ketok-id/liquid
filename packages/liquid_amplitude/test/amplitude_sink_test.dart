import 'package:amplitude_flutter/events/base_event.dart';
import 'package:amplitude_flutter/events/event_options.dart';
import 'package:amplitude_flutter/events/identify.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_amplitude/liquid_amplitude.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

/// Records what the sink asks Amplitude to do. `implements Amplitude` makes the
/// compiler verify every override against the real SDK signature.
class _FakeAmplitude implements Amplitude {
  final List<BaseEvent> events = [];
  final List<String?> userIds = [];
  final List<Identify> identifies = [];
  final List<({String type, dynamic name})> groups = [];
  final List<({String type, String name, Identify identify})> groupIdentifies =
      [];
  int resets = 0;
  int flushes = 0;
  bool? optedOut;

  @override
  Future<bool> isBuilt = Future<bool>.value(true);

  @override
  Future<void> track(BaseEvent event, [EventOptions? options]) async {
    events.add(event);
  }

  @override
  Future<void> setUserId(String? userId) async => userIds.add(userId);

  @override
  Future<void> identify(Identify identify, [EventOptions? options]) async {
    identifies.add(identify);
  }

  @override
  Future<void> setGroup(
    String groupType,
    dynamic groupName, [
    EventOptions? options,
  ]) async {
    groups.add((type: groupType, name: groupName));
  }

  @override
  Future<void> groupIdentify(
    String groupType,
    String groupName,
    Identify identify, [
    EventOptions? options,
  ]) async {
    groupIdentifies.add((type: groupType, name: groupName, identify: identify));
  }

  @override
  Future<void> setOptOut(bool enabled) async => optedOut = enabled;

  @override
  Future<void> reset() async => resets++;

  @override
  Future<void> flush() async => flushes++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Liquid> _client(AmplitudeSink sink) async {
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
  late _FakeAmplitude fake;
  late AmplitudeSink sink;

  setUp(() {
    fake = _FakeAmplitude();
    sink = AmplitudeSink(amplitude: fake);
  });

  test('track sends a BaseEvent with mapped properties', () async {
    final liquid = await _client(sink);

    liquid.track('checkout_started', {
      'cart_value': 42.0,
      'items': ['sku_1'],
      'dropped': null,
    });
    await liquid.flush();

    final event = fake.events.single;
    expect(event.eventType, 'checkout_started');
    expect(event.eventProperties!['cart_value'], 42.0);
    expect(event.eventProperties!['items'], ['sku_1']);
    expect(event.eventProperties!.containsKey('dropped'), isFalse);

    await liquid.dispose();
  });

  test('screen becomes a track event carrying the screen name', () async {
    final liquid = await _client(sink);

    liquid.screen('Cart');
    await liquid.flush();

    final event = fake.events.single;
    expect(event.eventType, 'Screen Viewed');
    expect(event.eventProperties!['screen_name'], 'Cart');

    await liquid.dispose();
  });

  test('identify sets the user id and sends trait operations', () async {
    final liquid = await _client(sink);

    liquid.identify('user_123', {'plan': 'pro'});
    await liquid.flush();

    expect(fake.userIds, ['user_123']);
    // Identify stores operations keyed by operation type ($set).
    expect(fake.identifies.single.properties.toString(), contains('plan'));

    await liquid.dispose();
  });

  test('identify with no traits skips the Identify call', () async {
    final liquid = await _client(sink);

    liquid.identify('user_123');
    await liquid.flush();

    expect(fake.userIds, ['user_123']);
    expect(fake.identifies, isEmpty);

    await liquid.dispose();
  });

  test('group sets the group and sends group properties', () async {
    final liquid = await _client(sink);

    liquid.group('acme_inc', {'seats': 40});
    await liquid.flush();

    expect(fake.groups.single.type, 'company');
    expect(fake.groups.single.name, 'acme_inc');
    expect(fake.groupIdentifies.single.name, 'acme_inc');

    await liquid.dispose();
  });

  test('alias never reaches Amplitude', () async {
    final liquid = await _client(sink);

    liquid.alias('user_123');
    await liquid.flush();

    expect(fake.events, isEmpty);
    expect(fake.userIds, isEmpty);

    await liquid.dispose();
  });

  test('reset clears Amplitude state', () async {
    final liquid = await _client(sink);

    await liquid.reset();
    await liquid.flush();

    expect(fake.resets, 1);
    await liquid.dispose();
  });

  test('applyConsent inverts granted into setOptOut', () async {
    await sink.init();

    await sink.applyConsent(granted: true);
    expect(fake.optedOut, isFalse, reason: 'granted -> not opted out');

    await sink.applyConsent(granted: false);
    expect(fake.optedOut, isTrue, reason: 'denied -> opted out');
  });
}
