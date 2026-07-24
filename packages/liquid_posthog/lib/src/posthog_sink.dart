import 'package:posthog_flutter/posthog_flutter.dart';

import 'package:liquid_analytics/liquid_analytics.dart';

import 'posthog_property_mapper.dart';

/// A [LiquidSink] that delivers analytics to
/// [PostHog](https://posthog.com) — product analytics, session replay and
/// feature flags, with an open-source/self-host option.
///
/// Unlike Firebase, PostHog models the full liquid surface natively:
///
/// | liquid message | PostHog call |
/// |---|---|
/// | `track`    | `capture` |
/// | `screen`   | `screen` |
/// | `identify` | `identify` |
/// | `group`    | `group` |
/// | `alias`    | `alias` |
/// | `reset`    | `reset` |
///
/// Provide [apiKey] to have the sink configure PostHog in [init]; if PostHog is
/// already set up elsewhere (natively or via `Posthog().setup`), omit it.
class PostHogSink extends LiquidSink {
  /// Creates the sink.
  ///
  /// If [apiKey] is given, [init] calls `Posthog().setup` with a
  /// [PostHogConfig] whose [host] is applied and which is passed to [configure]
  /// for further tuning (debug, session replay, lifecycle events, etc.).
  ///
  /// liquid's single-id `group(groupId)` maps onto PostHog's
  /// `(groupType, groupKey)` model using [defaultGroupType] as the type.
  PostHogSink({
    Posthog? posthog,
    this.apiKey,
    this.host,
    this.configure,
    this.defaultGroupType = 'company',
    this.mapper = const PostHogPropertyMapper(),
  }) : _injected = posthog;

  final Posthog? _injected;

  /// PostHog project API key. When non-null, [init] configures PostHog.
  final String? apiKey;

  /// PostHog instance host (e.g. `https://eu.i.posthog.com`). Applied only when
  /// [apiKey] is provided.
  final String? host;

  /// Hook to further customize the [PostHogConfig] before setup (debug flags,
  /// session replay, `captureApplicationLifecycleEvents`, …).
  final void Function(PostHogConfig config)? configure;

  /// The PostHog group type used for liquid `group` messages.
  final String defaultGroupType;

  /// Normalizes properties into PostHog-serializable values.
  final PostHogPropertyMapper mapper;

  late final Posthog _posthog = _injected ?? Posthog();

  @override
  String get id => 'posthog';

  @override
  Future<void> init() async {
    final apiKey = this.apiKey;
    if (apiKey == null) return; // assume PostHog is configured elsewhere
    final config = PostHogConfig(apiKey);
    final host = this.host;
    if (host != null) config.host = host;
    configure?.call(config);
    await _posthog.setup(config);
  }

  @override
  Future<void> deliver(LiquidMessage message) async {
    switch (message.type) {
      case LiquidMessageType.track:
        await _posthog.capture(
          eventName: message.name ?? 'event',
          properties: _nullIfEmpty(mapper.mapProperties(message.properties)),
        );
      case LiquidMessageType.screen:
        await _posthog.screen(
          screenName: message.name ?? '',
          properties: _nullIfEmpty(mapper.mapProperties(message.properties)),
        );
      case LiquidMessageType.identify:
        await _posthog.identify(
          userId: message.userId ?? message.name ?? '',
          userProperties: _nullIfEmpty(mapper.mapProperties(message.traits)),
        );
      case LiquidMessageType.group:
        await _posthog.group(
          groupType: defaultGroupType,
          groupKey: message.name ?? '',
          groupProperties: _nullIfEmpty(mapper.mapProperties(message.traits)),
        );
      case LiquidMessageType.alias:
        final alias = message.name;
        if (alias != null && alias.isNotEmpty) {
          await _posthog.alias(alias: alias);
        }
      case LiquidMessageType.reset:
        await _posthog.reset();
    }
  }

  @override
  Future<void> flush() => _posthog.flush();

  Map<String, Object>? _nullIfEmpty(Map<String, Object> map) =>
      map.isEmpty ? null : map;
}
