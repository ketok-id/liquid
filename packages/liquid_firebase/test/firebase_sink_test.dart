import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_firebase/liquid_firebase.dart';

/// Records what the sink asks Firebase to do.
///
/// `implements FirebaseAnalytics` means the compiler checks every override
/// against the real SDK signature, so a breaking upstream change fails the
/// build rather than surfacing at runtime. `noSuchMethod` absorbs the rest of
/// the (large) surface that this sink never touches.
class _FakeFirebaseAnalytics implements FirebaseAnalytics {
  final List<({String name, Map<String, Object>? parameters})> events = [];
  final List<({String? screenName, Map<String, Object>? parameters})> screens =
      [];
  final List<String?> userIds = [];
  final Map<String, String?> userProperties = {};
  int resets = 0;
  Map<String, bool?>? consent;

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {
    events.add((name: name, parameters: parameters));
  }

  @override
  Future<void> logScreenView({
    String? screenClass,
    String? screenName,
    Map<String, Object>? parameters,
    AnalyticsCallOptions? callOptions,
  }) async {
    screens.add((screenName: screenName, parameters: parameters));
  }

  @override
  Future<void> setUserId({
    String? id,
    AnalyticsCallOptions? callOptions,
  }) async {
    userIds.add(id);
  }

  @override
  Future<void> setUserProperty({
    required String name,
    required String? value,
    AnalyticsCallOptions? callOptions,
  }) async {
    userProperties[name] = value;
  }

  @override
  Future<void> resetAnalyticsData() async => resets++;

  @override
  Future<void> setConsent({
    bool? adStorageConsentGranted,
    bool? analyticsStorageConsentGranted,
    bool? adPersonalizationSignalsConsentGranted,
    bool? adUserDataConsentGranted,
    bool? functionalityStorageConsentGranted,
    bool? personalizationStorageConsentGranted,
    bool? securityStorageConsentGranted,
  }) async {
    consent = {
      'analytics': analyticsStorageConsentGranted,
      'ad': adStorageConsentGranted,
      'adUserData': adUserDataConsentGranted,
      'adPersonalization': adPersonalizationSignalsConsentGranted,
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Liquid> _client(FirebaseSink sink) async {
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
  late _FakeFirebaseAnalytics fake;
  late FirebaseSink sink;

  setUp(() {
    fake = _FakeFirebaseAnalytics();
    sink = FirebaseSink(analytics: fake);
  });

  test('track logs an event with sanitized name and parameters', () async {
    final liquid = await _client(sink);

    liquid.track('Checkout Started!', {
      'cart_value': 42.0,
      'is_gift': true, // -> 1
      'nested': {'a': 1}, // unsupported by Firebase -> dropped
    });
    await liquid.flush();

    final event = fake.events.single;
    expect(event.name, 'Checkout_Started_');
    expect(event.parameters, {'cart_value': 42.0, 'is_gift': 1});
    expect(event.parameters!.containsKey('nested'), isFalse);

    await liquid.dispose();
  });

  test('an event with no usable parameters passes null, not an empty map',
      () async {
    final liquid = await _client(sink);

    liquid.track('ping', {'nested': <String, Object?>{}});
    await liquid.flush();

    expect(fake.events.single.parameters, isNull);
    await liquid.dispose();
  });

  test('screen maps to logScreenView', () async {
    final liquid = await _client(sink);

    liquid.screen('Cart', {'items': 3});
    await liquid.flush();

    expect(fake.screens.single.screenName, 'Cart');
    expect(fake.screens.single.parameters, {'items': 3});
    expect(fake.events, isEmpty, reason: 'must not double-log as an event');

    await liquid.dispose();
  });

  test('identify sets the user id and one property per trait', () async {
    final liquid = await _client(sink);

    liquid.identify('user_123', {
      'plan': 'pro',
      'a_very_long_trait_name_that_exceeds_the_limit': 'x',
    });
    await liquid.flush();

    expect(fake.userIds, ['user_123']);
    expect(fake.userProperties['plan'], 'pro');
    // User-property names are capped at 24 characters.
    expect(
      fake.userProperties.keys.every((k) => k.length <= 24),
      isTrue,
      reason: 'names must be truncated to Firebase\'s user-property limit',
    );

    await liquid.dispose();
  });

  test('reset clears analytics data', () async {
    final liquid = await _client(sink);

    await liquid.reset();
    await liquid.flush();

    expect(fake.resets, 1);
    await liquid.dispose();
  });

  test('group and alias never reach Firebase', () async {
    final liquid = await _client(sink);

    liquid.group('acme_inc', {'seats': 40});
    liquid.alias('user_123');
    await liquid.flush();

    expect(fake.events, isEmpty);
    expect(fake.screens, isEmpty);
    expect(fake.userIds, isEmpty);
    await liquid.dispose();
  });

  test('applyConsent maps onto Firebase Consent Mode', () async {
    await sink.init();

    await sink.applyConsent(analyticsGranted: true, adsGranted: false);

    expect(fake.consent, {
      'analytics': true,
      'ad': false,
      'adUserData': false,
      'adPersonalization': false,
    });
  });
}
