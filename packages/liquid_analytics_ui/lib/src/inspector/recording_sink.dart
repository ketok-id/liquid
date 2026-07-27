import 'dart:collection';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

/// A [LiquidSink] that records messages for the in-app inspector and optional
/// DevTools timeline events.
///
/// ```dart
/// final recording = RecordingSink();
/// final liquid = Liquid(
///   sinks: [recording, FirebaseSink()],
///   consent: ConsentPolicy.allowAll,
/// );
/// // Pass [recording.controller] to [LiquidInspector].
/// ```
class RecordingSink extends LiquidSink {
  /// Creates a recording sink.
  ///
  /// [maxEntries] caps the ring buffer. When [postDevToolsEvents] is `true`
  /// (default in debug/profile), each message is also posted as a
  /// `Liquid.Message` service extension event for the DevTools timeline.
  RecordingSink({
    this.maxEntries = 200,
    bool? postDevToolsEvents,
    InspectorController? controller,
  })  : postDevToolsEvents = postDevToolsEvents ?? !kReleaseMode,
        controller = controller ?? InspectorController(maxEntries: maxEntries);

  @override
  String get id => 'recording';

  /// Maximum retained messages.
  final int maxEntries;

  /// Whether to emit `developer.postEvent` for DevTools.
  final bool postDevToolsEvents;

  /// Shared buffer observed by [LiquidInspector].
  final InspectorController controller;

  @override
  Future<void> deliver(LiquidMessage message) async {
    controller.add(message);
    if (postDevToolsEvents) {
      developer.postEvent('Liquid.Message', {
        'type': message.type.name,
        'name': message.name,
        'category': message.category.name,
        'properties': message.properties.map(
          (k, v) => MapEntry(k, v?.toString() ?? 'null'),
        ),
        'timestamp': message.timestamp.toIso8601String(),
      });
    }
  }
}

/// Ring buffer of recent [LiquidMessage]s for the inspector UI.
class InspectorController extends ChangeNotifier {
  /// Creates a controller that keeps at most [maxEntries] messages.
  InspectorController({this.maxEntries = 200});

  /// Maximum retained messages (oldest dropped first).
  final int maxEntries;

  final ListQueue<LiquidMessage> _messages = ListQueue();

  /// Newest-last view of recorded messages.
  List<LiquidMessage> get messages => List.unmodifiable(_messages);

  /// Number of recorded messages.
  int get length => _messages.length;

  /// Appends [message], trimming to [maxEntries].
  void add(LiquidMessage message) {
    _messages.addLast(message);
    while (_messages.length > maxEntries) {
      _messages.removeFirst();
    }
    notifyListeners();
  }

  /// Clears the buffer.
  void clear() {
    if (_messages.isEmpty) return;
    _messages.clear();
    notifyListeners();
  }
}
