import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../model/liquid_message.dart';
import 'liquid_sink.dart';

/// A sink that logs every message it receives. Handy during development and as
/// the reference implementation for building your own sinks.
///
/// Logging is **off in release builds** by default. Messages carry whatever
/// properties and traits the app attached, and platform logs are not private
/// — `logcat` and the unified log are readable outside the app — so a debug
/// sink left in a shipped build is a data leak that the consent gate does not
/// cover. Pass `enabled: true` to log in release anyway.
class DebugSink extends LiquidSink {
  /// Creates a debug sink. Provide [printer] to redirect output (e.g. to a
  /// test buffer); by default it uses `dart:developer` logging.
  ///
  /// [enabled] defaults to `!kReleaseMode`.
  DebugSink({this.printer, bool? enabled}) : enabled = enabled ?? !kReleaseMode;

  /// Optional custom output sink.
  final void Function(String line)? printer;

  /// Whether messages are logged at all. Defaults to `!kReleaseMode`.
  final bool enabled;

  @override
  String get id => 'debug';

  @override
  Future<void> deliver(LiquidMessage message) async {
    if (!enabled) return;
    final line = '[liquid] ${message.type.name} '
        '"${message.name ?? ''}" '
        'props=${message.properties} '
        'category=${message.category.name}';
    final printer = this.printer;
    if (printer != null) {
      printer(line);
    } else {
      developer.log(line, name: 'liquid');
    }
  }
}
