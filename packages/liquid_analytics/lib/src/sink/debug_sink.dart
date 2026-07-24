import 'dart:developer' as developer;

import '../model/liquid_message.dart';
import 'liquid_sink.dart';

/// A sink that logs every message it receives. Handy during development and as
/// the reference implementation for building your own sinks.
class DebugSink extends LiquidSink {
  /// Creates a debug sink. Provide [printer] to redirect output (e.g. to a
  /// test buffer); by default it uses `dart:developer` logging.
  DebugSink({this.printer});

  /// Optional custom output sink.
  final void Function(String line)? printer;

  @override
  String get id => 'debug';

  @override
  Future<void> deliver(LiquidMessage message) async {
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
