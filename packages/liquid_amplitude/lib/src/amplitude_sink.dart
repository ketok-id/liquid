import 'package:amplitude_flutter/amplitude.dart';
import 'package:amplitude_flutter/configuration.dart';
import 'package:amplitude_flutter/constants.dart';
import 'package:amplitude_flutter/events/base_event.dart';
import 'package:amplitude_flutter/events/identify.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

import 'amplitude_property_mapper.dart';

/// A [LiquidSink] that delivers analytics to
/// [Amplitude](https://amplitude.com) — product analytics with user and group
/// properties, regional endpoints, and client-side opt-out.
///
/// Message mapping:
///
/// | liquid message | Amplitude call |
/// |---|---|
/// | `track`    | `track(BaseEvent)` |
/// | `screen`   | `track` (`screenEventName` + `screen_name` property) |
/// | `identify` | `setUserId` + `identify(Identify)` for traits |
/// | `group`    | `setGroup` + `groupIdentify` for traits |
/// | `reset`    | `reset` |
///
/// Amplitude has no first-class `alias` API (identity is managed via
/// `userId` / `deviceId`), so this sink does not advertise
/// [LiquidCapability.alias].
///
/// Provide [apiKey] to construct and initialize Amplitude in [init]; if an
/// instance is already built, inject it via [amplitude].
class AmplitudeSink extends LiquidSink {
  /// Creates the sink.
  ///
  /// Exactly one of [apiKey] or a pre-built [amplitude] should be supplied.
  /// When [apiKey] is set, [init] builds [Configuration] with [serverZone],
  /// optional [serverUrl], and [optOut], then awaits [Amplitude.isBuilt].
  ///
  /// liquid's single-id `group(groupId)` maps onto Amplitude's
  /// `(groupType, groupName)` model using [groupType] as the type.
  AmplitudeSink({
    Amplitude? amplitude,
    this.apiKey,
    this.serverZone = ServerZone.us,
    this.serverUrl,
    this.optOut = false,
    this.groupType = 'company',
    this.screenEventName = 'Screen Viewed',
    this.screenNameProperty = 'screen_name',
    this.mapper = const AmplitudePropertyMapper(),
  }) : _injected = amplitude;

  final Amplitude? _injected;

  /// Amplitude project API key. When non-null, [init] constructs Amplitude.
  final String? apiKey;

  /// Amplitude data residency zone (`us` or `eu`).
  final ServerZone serverZone;

  /// Optional custom ingestion URL (proxy). Overrides the zone default when set.
  final String? serverUrl;

  /// When `true`, the SDK starts opted out until [applyConsent] / `setOptOut`.
  final bool optOut;

  /// The Amplitude group type used for liquid `group` messages.
  final String groupType;

  /// Event name used when mapping liquid `screen` messages.
  final String screenEventName;

  /// Property key that holds the screen name on screen events.
  final String screenNameProperty;

  /// Normalizes properties into Amplitude-serializable values.
  final AmplitudePropertyMapper mapper;

  Amplitude? _amplitude;

  /// The underlying Amplitude instance after [init], if ready.
  Amplitude get amplitude {
    final instance = _amplitude;
    if (instance == null) {
      throw StateError(
        'AmplitudeSink has not been initialized. Call init() first, or inject '
        'an Amplitude instance.',
      );
    }
    return instance;
  }

  @override
  String get id => 'amplitude';

  @override
  Set<LiquidCapability> get capabilities => const {
        LiquidCapability.track,
        LiquidCapability.screen,
        LiquidCapability.identify,
        LiquidCapability.group,
        LiquidCapability.reset,
      };

  @override
  Future<void> init() async {
    final injected = _injected;
    if (injected != null) {
      _amplitude = injected;
      await injected.isBuilt;
      return;
    }

    final apiKey = this.apiKey;
    if (apiKey == null) {
      throw StateError(
        'AmplitudeSink requires an apiKey or an injected Amplitude instance.',
      );
    }

    final config = Configuration(
      apiKey: apiKey,
      serverZone: serverZone,
      serverUrl: serverUrl,
      optOut: optOut,
    );
    final instance = Amplitude(config);
    await instance.isBuilt;
    _amplitude = instance;
  }

  @override
  Future<void> deliver(LiquidMessage message) async {
    final amp = amplitude;
    switch (message.type) {
      case LiquidMessageType.track:
        await amp.track(
          BaseEvent(
            message.name ?? 'event',
            eventProperties: _nullIfEmpty(
              mapper.mapProperties(message.properties),
            ),
          ),
        );
      case LiquidMessageType.screen:
        final properties = mapper.mapProperties(message.properties);
        final screenName = message.name;
        if (screenName != null && screenName.isNotEmpty) {
          properties[screenNameProperty] = screenName;
        }
        await amp.track(
          BaseEvent(
            screenEventName,
            eventProperties: _nullIfEmpty(properties),
          ),
        );
      case LiquidMessageType.identify:
        final userId = message.userId ?? message.name;
        if (userId != null && userId.isNotEmpty) {
          await amp.setUserId(userId);
        }
        final traits = mapper.mapProperties(message.traits);
        if (traits.isNotEmpty) {
          final identify = Identify();
          for (final entry in traits.entries) {
            identify.set(entry.key, entry.value);
          }
          await amp.identify(identify);
        }
      case LiquidMessageType.group:
        final groupName = message.name ?? '';
        if (groupName.isEmpty) return;
        await amp.setGroup(groupType, groupName);
        final traits = mapper.mapProperties(message.traits);
        if (traits.isNotEmpty) {
          final identify = Identify();
          for (final entry in traits.entries) {
            identify.set(entry.key, entry.value);
          }
          await amp.groupIdentify(groupType, groupName, identify);
        }
      case LiquidMessageType.reset:
        await amp.reset();
      case LiquidMessageType.alias:
        break; // unsupported by Amplitude Analytics
    }
  }

  @override
  Future<void> flush() => amplitude.flush();

  /// Bridges a liquid consent decision into Amplitude's client-side opt-out.
  ///
  /// Call from your consent controller listener so Amplitude itself honors the
  /// user's choice in addition to liquid's gate:
  ///
  /// ```dart
  /// liquid.consent.addListener(() {
  ///   amplitudeSink.applyConsent(
  ///     granted: liquid.consent.statusOf(ConsentCategory.analytics) ==
  ///         ConsentStatus.granted,
  ///   );
  /// });
  /// ```
  Future<void> applyConsent({required bool granted}) {
    // Amplitude's setOptOut(true) disables tracking.
    return amplitude.setOptOut(!granted);
  }

  Map<String, dynamic>? _nullIfEmpty(Map<String, dynamic> map) =>
      map.isEmpty ? null : map;
}
