import '../model/liquid_capability.dart';
import '../model/liquid_message.dart';
import 'liquid_sink.dart';

/// A sink that records every message in memory, for use in tests.
///
/// ```dart
/// final fake = FakeSink();
/// final liquid = Liquid(sinks: [fake], consent: ConsentPolicy.allowAll);
/// await liquid.init();
/// liquid.track('tapped_buy');
/// expect(fake.tracks.single.name, 'tapped_buy');
/// ```
class FakeSink extends LiquidSink {
  /// Creates a fake sink with an optional custom [id] and [capabilities].
  ///
  /// Set [failTimes] to make the next N [deliver] calls throw (for retry
  /// tests). [onDeliver] runs after a successful record.
  FakeSink({
    this.id = 'fake',
    Set<LiquidCapability>? capabilities,
    this.failTimes = 0,
    this.onDeliver,
  }) : _capabilities = capabilities;

  @override
  final String id;

  final Set<LiquidCapability>? _capabilities;

  /// Remaining forced failures from [deliver].
  int failTimes;

  /// Optional hook after a successful delivery.
  final void Function(LiquidMessage message)? onDeliver;

  @override
  Set<LiquidCapability> get capabilities => _capabilities ?? super.capabilities;

  /// Every message delivered to this sink, in order.
  final List<LiquidMessage> messages = [];

  /// Only the `track` messages.
  List<LiquidMessage> get tracks =>
      messages.where((m) => m.type == LiquidMessageType.track).toList();

  /// Only the `screen` messages.
  List<LiquidMessage> get screens =>
      messages.where((m) => m.type == LiquidMessageType.screen).toList();

  /// Whether the sink was flushed.
  bool flushed = false;

  @override
  Future<void> deliver(LiquidMessage message) async {
    if (failTimes > 0) {
      failTimes--;
      throw StateError('FakeSink($id) forced failure');
    }
    messages.add(message);
    onDeliver?.call(message);
  }

  @override
  Future<void> flush() async => flushed = true;

  /// Clears all recorded messages.
  void clear() {
    messages.clear();
    flushed = false;
  }
}
