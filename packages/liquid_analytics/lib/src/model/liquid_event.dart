import 'package:meta/meta.dart';

import '../consent/consent_category.dart';

/// Base class for strongly-typed analytics events.
///
/// Define events as small immutable classes instead of scattering string names
/// and untyped maps through your app. This gives you autocomplete, compile-time
/// safety and a single place to document each event — with no code-generation
/// build step.
///
/// ```dart
/// class CheckoutStarted extends LiquidEvent {
///   const CheckoutStarted({required this.cartValue});
///   final double cartValue;
///
///   @override
///   String get name => 'checkout_started';
///
///   @override
///   Map<String, Object?> get properties => {'cart_value': cartValue};
/// }
///
/// liquid.log(const CheckoutStarted(cartValue: 42));
/// ```
@immutable
abstract class LiquidEvent {
  /// Const constructor so subclasses can be const.
  const LiquidEvent();

  /// The event name sent to providers.
  String get name;

  /// The event properties. Defaults to empty.
  Map<String, Object?> get properties => const {};

  /// The privacy category used by the consent gate. Defaults to
  /// [ConsentCategory.analytics].
  ConsentCategory get category => ConsentCategory.analytics;
}
