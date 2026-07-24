import 'package:flutter/widgets.dart';

import 'liquid.dart';

/// A [NavigatorObserver] that emits a `screen` event on every route change,
/// giving you automatic screen tracking with no per-screen instrumentation.
///
/// ```dart
/// MaterialApp(
///   navigatorObservers: [LiquidNavigatorObserver(liquid)],
/// );
/// ```
///
/// By default the route's [RouteSettings.name] is used as the screen name;
/// routes without a name are skipped. Supply [nameExtractor] to customize.
class LiquidNavigatorObserver extends NavigatorObserver {
  /// Creates an observer that reports screens to [_liquid].
  LiquidNavigatorObserver(
    this._liquid, {
    this.nameExtractor = defaultNameExtractor,
  });

  final Liquid _liquid;

  /// Extracts a screen name from a route, or `null` to skip it.
  final String? Function(Route<dynamic> route) nameExtractor;

  /// Default extractor: uses [RouteSettings.name].
  static String? defaultNameExtractor(Route<dynamic> route) =>
      route.settings.name;

  void _send(Route<dynamic>? route) {
    if (route == null) return;
    final name = nameExtractor(route);
    if (name != null && name.isNotEmpty) _liquid.screen(name);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _send(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _send(newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _send(previousRoute);
  }
}
