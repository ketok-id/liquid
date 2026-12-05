import 'package:flutter/widgets.dart';

import 'clarity_recorder.dart';

/// Pauses Clarity's recording while a sensitive page is on top of the
/// navigator, so nothing on it is captured at all.
///
/// Masking hides parts of a screen in the recording; pausing captures no
/// frames, taps or screen names for the page. Use it for screens where any
/// leak is unacceptable: payment, identity verification, password or PIN
/// entry.
///
/// ```dart
/// MaterialApp(
///   navigatorObservers: [
///     ClarityRouteObserver.names(
///       recorder: recorder,
///       routeNames: {'/checkout/payment', '/kyc'},
///     ),
///   ],
/// );
/// ```
///
/// Only [PageRoute]s change the decision. A dialog or bottom sheet keeps the
/// state of the page beneath it, so a dialog opened over a paused page does
/// not resume recording. Wrap sensitive content inside dialogs in
/// `ClarityMask` instead.
///
/// The pause is lifted only when no other reason (another observer, or a
/// withdrawn consent) still holds it.
class ClarityRouteObserver extends NavigatorObserver {
  /// Pauses while the top page route satisfies [shouldPause].
  ClarityRouteObserver({required this.recorder, required this.shouldPause});

  /// Pauses while the top page route's `settings.name` is in [routeNames].
  ClarityRouteObserver.names({
    required ClarityRecorder recorder,
    required Set<String> routeNames,
  }) : this(
         recorder: recorder,
         shouldPause: (route) => routeNames.contains(route.settings.name),
       );

  /// The recorder to pause.
  final ClarityRecorder recorder;

  /// Whether recording must be paused while [route] is the top page.
  final bool Function(Route<dynamic> route) shouldPause;

  Route<dynamic>? _top;

  void _show(Route<dynamic>? route) {
    if (route is! PageRoute) return;
    _top = route;
    if (shouldPause(route)) {
      recorder.pauseFor(this);
    } else {
      recorder.resumeFor(this);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _show(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _show(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute == _top || oldRoute == null) _show(newRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route == _top) _show(previousRoute);
  }
}
