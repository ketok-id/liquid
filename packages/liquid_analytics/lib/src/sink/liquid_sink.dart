import '../model/liquid_capability.dart';
import '../model/liquid_message.dart';

/// A destination that receives analytics messages.
///
/// Each provider (Firebase, Mixpanel, PostHog, …) ships as a separate
/// `liquid_<provider>` package containing one [LiquidSink] implementation. A
/// sink translates the provider-agnostic [LiquidMessage] into calls on that
/// vendor's SDK.
///
/// Implementations should be resilient: throwing from [deliver] is caught by
/// the client and reported, and never blocks other sinks.
abstract class LiquidSink {
  /// A stable, unique id used for consent mapping, debugging and de-duplication.
  /// Convention: the provider name, e.g. `'firebase'`, `'mixpanel'`.
  String get id;

  /// The message types this sink can handle. Defaults to all of them.
  Set<LiquidCapability> get capabilities => const {
        LiquidCapability.track,
        LiquidCapability.screen,
        LiquidCapability.identify,
        LiquidCapability.group,
        LiquidCapability.alias,
        LiquidCapability.reset,
      };

  /// Called once before the sink receives any messages. Do SDK setup here.
  Future<void> init() async {}

  /// Delivers a single message to the provider.
  Future<void> deliver(LiquidMessage message);

  /// Flushes any buffered/queued events to the provider's backend.
  Future<void> flush() async {}

  /// Releases resources. Called when the owning [Liquid] is disposed.
  Future<void> dispose() async {}
}
