import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:segment_analytics/analytics.dart';
import 'package:segment_analytics/client.dart';
import 'package:segment_analytics/state.dart';

import 'segment_property_mapper.dart';

/// A [LiquidSink] that delivers analytics to
/// [Segment](https://segment.com) as **one destination** — not as liquid's hub.
///
/// liquid already owns multi-provider fan-out and consent. This adapter sends
/// the normalized envelope to Segment Cloud (via the official
/// `segment_analytics` client) so Segment destinations can still be used when
/// you want them, without routing *all* liquid traffic through Segment.
///
/// Message mapping (Segment Spec 1:1):
///
/// | liquid message | Segment call |
/// |---|---|
/// | `track`    | `track` |
/// | `screen`   | `screen` |
/// | `identify` | `identify` |
/// | `group`    | `group` |
/// | `alias`    | `alias` |
/// | `reset`    | `reset` |
///
/// Provide [writeKey] to construct the client in [init]; if Segment is already
/// set up, inject the [Analytics] instance.
class SegmentSink extends LiquidSink {
  /// Creates the sink.
  ///
  /// Exactly one of [writeKey] or a pre-built [analytics] should be supplied.
  /// When [writeKey] is set, [init] calls [createClient] with a
  /// [Configuration] using optional [apiHost] (regional endpoint), [debug], and
  /// [trackApplicationLifecycleEvents].
  ///
  /// [autoAddSegmentDestination] defaults to `true` so events reach Segment
  /// Cloud. Set it to `false` only if you attach your own destination plugins
  /// on an injected client.
  SegmentSink({
    Analytics? analytics,
    this.writeKey,
    this.apiHost,
    this.debug = false,
    this.trackApplicationLifecycleEvents = false,
    this.autoAddSegmentDestination = true,
    this.mapper = const SegmentPropertyMapper(),
  }) : _injected = analytics;

  final Analytics? _injected;

  /// Segment source write key. When non-null, [init] constructs the client.
  final String? writeKey;

  /// Optional Segment API host (e.g. regional `api.segment.io/v1` override).
  final String? apiHost;

  /// Enables Segment SDK debug logging.
  final bool debug;

  /// When `true`, Segment emits its own app lifecycle events.
  final bool trackApplicationLifecycleEvents;

  /// When `true` (default), the Segment Cloud destination plugin is added.
  final bool autoAddSegmentDestination;

  /// Normalizes properties and traits into Segment Spec shapes.
  final SegmentPropertyMapper mapper;

  Analytics? _analytics;
  bool _ownsClient = false;

  /// The underlying Segment client after [init], if ready.
  Analytics get analytics {
    final instance = _analytics;
    if (instance == null) {
      throw StateError(
        'SegmentSink has not been initialized. Call init() first, or inject '
        'an Analytics instance.',
      );
    }
    return instance;
  }

  @override
  String get id => 'segment';

  @override
  Future<void> init() async {
    final injected = _injected;
    if (injected != null) {
      _analytics = injected;
      _ownsClient = false;
      return;
    }

    final writeKey = this.writeKey;
    if (writeKey == null) {
      throw StateError(
        'SegmentSink requires a writeKey or an injected Analytics instance.',
      );
    }

    _analytics = createClient(
      Configuration(
        writeKey,
        apiHost: apiHost,
        debug: debug,
        trackApplicationLifecycleEvents: trackApplicationLifecycleEvents,
        autoAddSegmentDestination: autoAddSegmentDestination,
      ),
    );
    _ownsClient = true;
  }

  @override
  Future<void> deliver(LiquidMessage message) async {
    final client = analytics;
    switch (message.type) {
      case LiquidMessageType.track:
        await client.track(
          message.name ?? 'event',
          properties: _nullIfEmpty(mapper.mapProperties(message.properties)),
        );
      case LiquidMessageType.screen:
        await client.screen(
          message.name ?? '',
          properties: _nullIfEmpty(mapper.mapProperties(message.properties)),
        );
      case LiquidMessageType.identify:
        await client.identify(
          userId: message.userId ?? message.name,
          userTraits: mapper.mapUserTraits(message.traits),
        );
      case LiquidMessageType.group:
        final groupId = message.name ?? '';
        if (groupId.isEmpty) return;
        await client.group(
          groupId,
          groupTraits: mapper.mapGroupTraits(message.traits),
        );
      case LiquidMessageType.alias:
        final alias = message.name;
        if (alias == null || alias.isEmpty) return;
        await client.alias(alias);
      case LiquidMessageType.reset:
        await client.reset();
    }
  }

  @override
  Future<void> flush() => analytics.flush();

  @override
  Future<void> dispose() async {
    if (_ownsClient) {
      await analytics.cleanup();
    }
    _analytics = null;
    _ownsClient = false;
  }

  Map<String, dynamic>? _nullIfEmpty(Map<String, dynamic> map) =>
      map.isEmpty ? null : map;
}
