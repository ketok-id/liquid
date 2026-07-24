import 'dart:async';

import '../model/liquid_message.dart';

/// A transform applied to every [LiquidMessage] before it reaches the sinks.
///
/// Middleware runs in registration order. Return the (possibly modified)
/// message to continue the pipeline, or `null` to drop the event entirely.
abstract class LiquidMiddleware {
  /// Transforms [message], or returns `null` to drop it.
  FutureOr<LiquidMessage?> apply(LiquidMessage message);
}
