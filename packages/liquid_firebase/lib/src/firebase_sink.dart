import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

import 'firebase_event_mapper.dart';

/// A [LiquidSink] that delivers analytics to Firebase Analytics (Google
/// Analytics for Firebase / GA4).
///
/// Firebase must already be initialized (`Firebase.initializeApp(...)`) before
/// this sink is used. liquid message types map onto the SDK as follows:
///
/// | liquid message | Firebase call |
/// |---|---|
/// | `track`    | `logEvent` |
/// | `screen`   | `logScreenView` |
/// | `identify` | `setUserId` + `setUserProperty` per trait |
/// | `reset`    | `resetAnalyticsData` |
///
/// Firebase has no `group` or `alias` concept, so those messages are ignored
/// (and this sink does not advertise those capabilities).
class FirebaseSink extends LiquidSink {
  /// Creates the sink. Inject [analytics] to use a specific
  /// [FirebaseAnalytics] instance; otherwise [FirebaseAnalytics.instance] is
  /// used. Provide a custom [mapper] to tune name/value sanitization.
  FirebaseSink({
    FirebaseAnalytics? analytics,
    this.mapper = const FirebaseEventMapper(),
  }) : _injected = analytics;

  final FirebaseAnalytics? _injected;

  /// The mapper that sanitizes events into Firebase-legal shapes.
  final FirebaseEventMapper mapper;

  late final FirebaseAnalytics _analytics =
      _injected ?? FirebaseAnalytics.instance;

  @override
  String get id => 'firebase';

  @override
  Set<LiquidCapability> get capabilities => const {
        LiquidCapability.track,
        LiquidCapability.screen,
        LiquidCapability.identify,
        LiquidCapability.reset,
      };

  @override
  Future<void> deliver(LiquidMessage message) async {
    switch (message.type) {
      case LiquidMessageType.track:
        final parameters = mapper.sanitizeParameters(message.properties);
        await _analytics.logEvent(
          name: mapper.sanitizeName(message.name ?? 'event'),
          parameters: parameters.isEmpty ? null : parameters,
        );
      case LiquidMessageType.screen:
        final parameters = mapper.sanitizeParameters(message.properties);
        await _analytics.logScreenView(
          screenName: message.name,
          parameters: parameters.isEmpty ? null : parameters,
        );
      case LiquidMessageType.identify:
        await _analytics.setUserId(id: message.userId ?? message.name);
        for (final trait in message.traits.entries) {
          await _analytics.setUserProperty(
            name: mapper.sanitizeUserPropertyName(trait.key),
            value: mapper.userPropertyValue(trait.value),
          );
        }
      case LiquidMessageType.reset:
        await _analytics.resetAnalyticsData();
      case LiquidMessageType.group:
      case LiquidMessageType.alias:
        break; // unsupported by Firebase Analytics
    }
  }

  /// Bridges a liquid consent decision into Firebase
  /// [Consent Mode](https://developers.google.com/tag-platform/security/guides/consent).
  ///
  /// Call this from your consent controller listener so Firebase itself honors
  /// the user's choice in addition to liquid's gate:
  ///
  /// ```dart
  /// liquid.consent.addListener(() {
  ///   firebaseSink.applyConsent(
  ///     analyticsGranted: liquid.consent.statusOf(ConsentCategory.analytics) ==
  ///         ConsentStatus.granted,
  ///     adsGranted: liquid.consent.statusOf(ConsentCategory.marketing) ==
  ///         ConsentStatus.granted,
  ///   );
  /// });
  /// ```
  Future<void> applyConsent({
    required bool analyticsGranted,
    bool? adsGranted,
  }) {
    return _analytics.setConsent(
      analyticsStorageConsentGranted: analyticsGranted,
      adStorageConsentGranted: adsGranted,
      adUserDataConsentGranted: adsGranted,
      adPersonalizationSignalsConsentGranted: adsGranted,
    );
  }
}
