import 'dart:async';

import 'package:flutter/widgets.dart';

/// Flushes the analytics client when the app is backgrounded or detached.
class LifecycleFlusher with WidgetsBindingObserver {
  /// Creates a flusher that invokes [onFlush] on pause/detach.
  LifecycleFlusher({required this.onFlush});

  /// Called when a lifecycle flush should run.
  final Future<void> Function() onFlush;

  bool _bound = false;

  /// Starts observing app lifecycle changes.
  ///
  /// No-ops when a [WidgetsBinding] is not available (headless unit tests).
  void bind() {
    if (_bound) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _bound = true;
    } catch (_) {
      // No Flutter binding in this environment.
    }
  }

  /// Stops observing.
  void unbind() {
    if (!_bound) return;
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {
      // Binding already torn down.
    }
    _bound = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      unawaited(onFlush());
    }
  }
}
