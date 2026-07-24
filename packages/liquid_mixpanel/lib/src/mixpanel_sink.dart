import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:mixpanel_flutter/mixpanel_flutter.dart';

import 'mixpanel_property_mapper.dart';

/// A [LiquidSink] that delivers analytics to
/// [Mixpanel](https://mixpanel.com) — product analytics with People profiles,
/// Group Analytics, and client-side opt-out.
///
/// Mixpanel covers liquid's full surface:
///
/// | liquid message | Mixpanel call |
/// |---|---|
/// | `track`    | `track` |
/// | `screen`   | `track` (`screenEventName` + `screen_name` property) |
/// | `identify` | `identify` + `People.set` per trait |
/// | `group`    | `setGroup` + `MixpanelGroup.set` per trait |
/// | `alias`    | `alias(alias, currentDistinctId)` |
/// | `reset`    | `reset` |
///
/// Provide [token] to have the sink call [Mixpanel.init] in [init]; if Mixpanel
/// is already initialized elsewhere, inject the instance via [mixpanel].
class MixpanelSink extends LiquidSink {
  /// Creates the sink.
  ///
  /// Exactly one of [token] or a pre-built [mixpanel] should be supplied.
  /// When [token] is set, [init] calls [Mixpanel.init] with
  /// [trackAutomaticEvents], optional [serverURL] (EU/India/proxy), and
  /// [optOutTrackingDefault].
  ///
  /// liquid's single-id `group(groupId)` maps onto Mixpanel's
  /// `(groupKey, groupID)` model using [groupKey] as the key type.
  MixpanelSink({
    Mixpanel? mixpanel,
    this.token,
    this.trackAutomaticEvents = false,
    this.serverURL,
    this.optOutTrackingDefault = false,
    this.groupKey = 'company',
    this.screenEventName = 'Screen Viewed',
    this.screenNameProperty = 'screen_name',
    this.mapper = const MixpanelPropertyMapper(),
  }) : _injected = mixpanel;

  final Mixpanel? _injected;

  /// Mixpanel project token. When non-null, [init] configures Mixpanel.
  final String? token;

  /// Whether Mixpanel collects common mobile lifecycle events.
  final bool trackAutomaticEvents;

  /// Optional API base URL (e.g. `https://api-eu.mixpanel.com`).
  final String? serverURL;

  /// When `true`, the SDK starts opted out until [applyConsent] / `optInTracking`.
  final bool optOutTrackingDefault;

  /// The Mixpanel group key used for liquid `group` messages.
  final String groupKey;

  /// Event name used when mapping liquid `screen` messages.
  final String screenEventName;

  /// Property key that holds the screen name on screen events.
  final String screenNameProperty;

  /// Normalizes properties into Mixpanel-serializable values.
  final MixpanelPropertyMapper mapper;

  Mixpanel? _mixpanel;

  /// The underlying Mixpanel instance after [init], if ready.
  Mixpanel get mixpanel {
    final instance = _mixpanel;
    if (instance == null) {
      throw StateError(
        'MixpanelSink has not been initialized. Call init() first, or inject '
        'a Mixpanel instance.',
      );
    }
    return instance;
  }

  @override
  String get id => 'mixpanel';

  @override
  Future<void> init() async {
    final injected = _injected;
    if (injected != null) {
      _mixpanel = injected;
      return;
    }

    final token = this.token;
    if (token == null) {
      throw StateError(
        'MixpanelSink requires a token or an injected Mixpanel instance.',
      );
    }

    _mixpanel = await Mixpanel.init(
      token,
      trackAutomaticEvents: trackAutomaticEvents,
      optOutTrackingDefault: optOutTrackingDefault,
      serverURL: serverURL,
    );
  }

  @override
  Future<void> deliver(LiquidMessage message) async {
    final mp = mixpanel;
    switch (message.type) {
      case LiquidMessageType.track:
        await mp.track(
          message.name ?? 'event',
          properties: _nullIfEmpty(mapper.mapProperties(message.properties)),
        );
      case LiquidMessageType.screen:
        final properties = mapper.mapProperties(message.properties);
        final screenName = message.name;
        if (screenName != null && screenName.isNotEmpty) {
          properties[screenNameProperty] = screenName;
        }
        await mp.track(
          screenEventName,
          properties: _nullIfEmpty(properties),
        );
      case LiquidMessageType.identify:
        final distinctId = message.userId ?? message.name ?? '';
        if (distinctId.isNotEmpty) {
          await mp.identify(distinctId);
        }
        final people = mp.getPeople();
        for (final trait in mapper.mapProperties(message.traits).entries) {
          people.set(trait.key, trait.value);
        }
      case LiquidMessageType.group:
        final groupId = message.name ?? '';
        if (groupId.isEmpty) return;
        mp.setGroup(groupKey, groupId);
        final group = mp.getGroup(groupKey, groupId);
        for (final trait in mapper.mapGroupProperties(message.traits).entries) {
          group.set(trait.key, trait.value);
        }
      case LiquidMessageType.alias:
        final alias = message.name;
        if (alias == null || alias.isEmpty) return;
        final distinctId = await mp.getDistinctId();
        if (distinctId.isEmpty) return;
        mp.alias(alias, distinctId);
      case LiquidMessageType.reset:
        await mp.reset();
    }
  }

  @override
  Future<void> flush() => mixpanel.flush();

  /// Bridges a liquid consent decision into Mixpanel's client-side opt-out.
  ///
  /// Call from your consent controller listener so Mixpanel itself honors the
  /// user's choice in addition to liquid's gate:
  ///
  /// ```dart
  /// liquid.consent.addListener(() {
  ///   mixpanelSink.applyConsent(
  ///     granted: liquid.consent.statusOf(ConsentCategory.analytics) ==
  ///         ConsentStatus.granted,
  ///   );
  /// });
  /// ```
  void applyConsent({required bool granted}) {
    if (granted) {
      mixpanel.optInTracking();
    } else {
      mixpanel.optOutTracking();
    }
  }

  Map<String, dynamic>? _nullIfEmpty(Map<String, dynamic> map) =>
      map.isEmpty ? null : map;
}
