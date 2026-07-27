import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

/// A [NavigatorObserver] for [GoRouter] that emits liquid `screen` events.
///
/// ```dart
/// final router = GoRouter(
///   observers: [LiquidGoRouterObserver(liquid)],
///   routes: [
///     GoRoute(path: '/', name: 'home', builder: ...),
///     GoRoute(path: '/cart', name: 'cart', builder: ...),
///   ],
/// );
/// ```
///
/// By default the route's [RouteSettings.name] is used (set via
/// [GoRoute.name]). Supply [nameExtractor] to customize. For full URI/path
/// tracking independent of `name`, see [LiquidGoRouterBinding].
class LiquidGoRouterObserver extends NavigatorObserver {
  /// Creates an observer that reports screens to [liquid].
  LiquidGoRouterObserver(
    this.liquid, {
    this.nameExtractor = defaultNameExtractor,
  });

  /// Client that receives screen events.
  final Liquid liquid;

  /// Extracts a screen name from a route, or `null` to skip it.
  final String? Function(Route<dynamic> route) nameExtractor;

  /// Default extractor: uses [RouteSettings.name].
  static String? defaultNameExtractor(Route<dynamic> route) {
    final name = route.settings.name;
    if (name != null && name.isNotEmpty) return name;
    return null;
  }

  void _send(Route<dynamic>? route) {
    if (route == null) return;
    final name = nameExtractor(route);
    if (name != null && name.isNotEmpty) {
      liquid.screen(name);
    }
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

/// Listens to [GoRouter] location changes and reports the matched path as a
/// liquid `screen` event.
///
/// Prefer this when you want `/product/42` rather than a static route name.
/// Call [attach] once after creating the router (e.g. in `main`), and
/// [detach] when disposing.
///
/// ```dart
/// final binding = LiquidGoRouterBinding(liquid, router)..attach();
/// // ...
/// binding.detach();
/// ```
class LiquidGoRouterBinding {
  /// Creates a binding between [liquid] and [router].
  LiquidGoRouterBinding(
    this.liquid,
    this.router, {
    this.includeQueryParams = false,
  });

  /// Client that receives screen events.
  final Liquid liquid;

  /// Router whose location is observed.
  final GoRouter router;

  /// When `true`, query parameters are kept in the reported name.
  final bool includeQueryParams;

  String? _last;
  bool _attached = false;

  /// Starts listening for location changes and emits the current location.
  void attach() {
    if (_attached) return;
    router.routerDelegate.addListener(_onChange);
    _attached = true;
    _onChange();
  }

  /// Stops listening.
  void detach() {
    if (!_attached) return;
    router.routerDelegate.removeListener(_onChange);
    _attached = false;
  }

  void _onChange() {
    final config = router.routerDelegate.currentConfiguration;
    if (config.isEmpty) return;
    final uri = config.uri;
    final name = includeQueryParams
        ? uri.toString()
        : (uri.path.isEmpty ? '/' : uri.path);
    if (name == _last) return;
    _last = name;
    liquid.screen(name);
  }
}
