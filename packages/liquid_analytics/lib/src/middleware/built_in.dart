import 'dart:math';

import '../model/liquid_message.dart';
import 'middleware.dart';

/// Merges a fixed set of context values into every message. App-level context
/// (`app_version`, `environment`, …) is a good fit. Message-level context wins
/// over these defaults.
class GlobalContext implements LiquidMiddleware {
  /// Creates the middleware with the [context] to merge in.
  GlobalContext(this.context);

  /// The context values to merge into every message.
  final Map<String, Object?> context;

  @override
  LiquidMessage apply(LiquidMessage message) =>
      message.copyWith(context: {...context, ...message.context});
}

/// Replaces the values of sensitive keys in `properties` and `traits` so PII
/// never reaches a provider. Redaction happens by exact key match.
class PiiRedactor implements LiquidMiddleware {
  /// Redacts the given [fields], substituting [replacement].
  PiiRedactor({required this.fields, this.replacement = '[redacted]'});

  /// The property/trait keys to redact.
  final Set<String> fields;

  /// The value substituted for redacted fields.
  final Object replacement;

  Map<String, Object?> _scrub(Map<String, Object?> source) {
    if (source.isEmpty || fields.isEmpty) return source;
    return {
      for (final entry in source.entries)
        entry.key: fields.contains(entry.key) ? replacement : entry.value,
    };
  }

  @override
  LiquidMessage apply(LiquidMessage message) => message.copyWith(
        properties: _scrub(message.properties),
        traits: _scrub(message.traits),
      );
}

/// Probabilistically drops a fraction of high-volume `track` events to reduce
/// cost, optionally restricted to specific event [names].
class Sampler implements LiquidMiddleware {
  /// Keeps events with probability [rate] (0.0–1.0). When [names] is given,
  /// only those event names are subject to sampling; everything else passes.
  Sampler({required this.rate, this.names, Random? random})
      : _random = random ?? Random();

  /// The keep probability, 0.0–1.0.
  final double rate;

  /// If non-null, only these event names are sampled.
  final Set<String>? names;

  final Random _random;

  @override
  LiquidMessage? apply(LiquidMessage message) {
    if (message.type != LiquidMessageType.track) return message;
    final names = this.names;
    if (names != null && !names.contains(message.name)) return message;
    return _random.nextDouble() < rate ? message : null;
  }
}

/// Renames property keys according to [mapping]. Useful when a destination
/// expects a different naming convention than your app's canonical one.
class PropertyRenamer implements LiquidMiddleware {
  /// Creates a renamer from old key → new key [mapping].
  PropertyRenamer(this.mapping);

  /// Old-key to new-key mapping.
  final Map<String, String> mapping;

  @override
  LiquidMessage apply(LiquidMessage message) {
    if (message.properties.isEmpty) return message;
    return message.copyWith(
      properties: {
        for (final entry in message.properties.entries)
          mapping[entry.key] ?? entry.key: entry.value,
      },
    );
  }
}
