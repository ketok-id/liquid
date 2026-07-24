import 'package:meta/meta.dart';

import '../consent/consent_category.dart';
import 'liquid_capability.dart';

/// The kind of an analytics [LiquidMessage].
enum LiquidMessageType {
  /// A custom named event.
  track,

  /// A screen/page view.
  screen,

  /// Association of a user id and traits.
  identify,

  /// Association of a user with an account/organization.
  group,

  /// Merge of an anonymous id into a known id.
  alias,

  /// Clearing of the current user/session.
  reset,
}

/// The normalized, provider-agnostic envelope that flows through the pipeline.
///
/// Everything the app emits — whether via the string API ([Liquid.track]) or a
/// typed [LiquidEvent] — is converted into a [LiquidMessage]. Middleware
/// transforms messages, the consent gate decides whether they may be
/// delivered, and each [LiquidSink] maps them onto its provider's SDK.
@immutable
class LiquidMessage {
  /// Creates an analytics message. [timestamp] defaults to [DateTime.now].
  LiquidMessage({
    required this.type,
    this.name,
    Map<String, Object?> properties = const {},
    this.userId,
    Map<String, Object?> traits = const {},
    Map<String, Object?> context = const {},
    DateTime? timestamp,
    this.category = ConsentCategory.analytics,
  })  : properties = Map.unmodifiable(properties),
        traits = Map.unmodifiable(traits),
        context = Map.unmodifiable(context),
        timestamp = timestamp ?? DateTime.now();

  /// The kind of message.
  final LiquidMessageType type;

  /// Event name (for `track`) or screen name (for `screen`), otherwise the id
  /// for `identify`/`group`/`alias`.
  final String? name;

  /// Event properties.
  final Map<String, Object?> properties;

  /// The currently identified user, if any.
  final String? userId;

  /// User/group traits (for `identify`/`group`).
  final Map<String, Object?> traits;

  /// Global context merged in by the client and middleware (app version,
  /// locale, device, etc.).
  final Map<String, Object?> context;

  /// When the message was created.
  final DateTime timestamp;

  /// The privacy category used by the consent gate.
  final ConsentCategory category;

  /// The [LiquidCapability] a sink must advertise to receive this message.
  LiquidCapability get capability => switch (type) {
        LiquidMessageType.track => LiquidCapability.track,
        LiquidMessageType.screen => LiquidCapability.screen,
        LiquidMessageType.identify => LiquidCapability.identify,
        LiquidMessageType.group => LiquidCapability.group,
        LiquidMessageType.alias => LiquidCapability.alias,
        LiquidMessageType.reset => LiquidCapability.reset,
      };

  /// Returns a copy with the given fields replaced.
  LiquidMessage copyWith({
    String? name,
    Map<String, Object?>? properties,
    String? userId,
    Map<String, Object?>? traits,
    Map<String, Object?>? context,
    ConsentCategory? category,
  }) {
    return LiquidMessage(
      type: type,
      name: name ?? this.name,
      properties: properties ?? this.properties,
      userId: userId ?? this.userId,
      traits: traits ?? this.traits,
      context: context ?? this.context,
      timestamp: timestamp,
      category: category ?? this.category,
    );
  }

  /// Serializes this message for the offline delivery queue.
  Map<String, Object?> toJson() => {
        'type': type.name,
        'name': name,
        'properties': _jsonMap(properties),
        'userId': userId,
        'traits': _jsonMap(traits),
        'context': _jsonMap(context),
        'timestamp': timestamp.toIso8601String(),
        'category': category.name,
      };

  /// Restores a message from [toJson] output.
  factory LiquidMessage.fromJson(Map<String, Object?> json) {
    return LiquidMessage(
      type: LiquidMessageType.values.byName(json['type']! as String),
      name: json['name'] as String?,
      properties: _fromJsonMap(json['properties']),
      userId: json['userId'] as String?,
      traits: _fromJsonMap(json['traits']),
      context: _fromJsonMap(json['context']),
      timestamp: DateTime.parse(json['timestamp']! as String),
      category: ConsentCategory.values.byName(json['category']! as String),
    );
  }

  static Map<String, Object?> _jsonMap(Map<String, Object?> input) {
    final out = <String, Object?>{};
    for (final entry in input.entries) {
      out[entry.key] = _jsonValue(entry.value);
    }
    return out;
  }

  static Object? _jsonValue(Object? value) {
    return switch (value) {
      null || num() || bool() || String() => value,
      final DateTime d => d.toIso8601String(),
      final Enum e => e.name,
      final Map<Object?, Object?> map => {
          for (final e in map.entries) e.key.toString(): _jsonValue(e.value),
        },
      final Iterable<Object?> list => list.map(_jsonValue).toList(),
      _ => value.toString(),
    };
  }

  static Map<String, Object?> _fromJsonMap(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries) e.key.toString(): e.value as Object?,
    };
  }

  @override
  String toString() =>
      'LiquidMessage(${type.name}, name: $name, properties: $properties, '
      'category: ${category.name})';
}
