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
  FakeSink({this.id = 'fake', Set<LiquidCapability>? capabilities})
      : _capabilities = capabilities;

  @override
  final String id;

  final Set<LiquidCapability>? _capabilities;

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
  Future<void> deliver(LiquidMessage message) async => messages.add(message);

  @override
  Future<void> flush() async => flushed = true;

  /// Clears all recorded messages.
  void clear() {
    messages.clear();
    flushed = false;
  }
}
