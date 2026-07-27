import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('RecordingSink stores messages on the inspector controller', () async {
    final recording = RecordingSink(postDevToolsEvents: false);
    final liquid = Liquid(
      sinks: [recording],
      consent: ConsentPolicy.allowAll,
      delivery: const DeliveryOptions(flushOnBackground: false),
    );
    await liquid.init();

    liquid.track('a', {'n': 1});
    liquid.screen('Home');
    await _settle();

    expect(recording.controller.length, 2);
    expect(recording.controller.messages.first.name, 'a');
    expect(recording.controller.messages.last.type, LiquidMessageType.screen);

    recording.controller.clear();
    expect(recording.controller.length, 0);
    await liquid.dispose();
  });

  test('InspectorController respects maxEntries', () {
    final c = InspectorController(maxEntries: 2);
    c.add(LiquidMessage(type: LiquidMessageType.track, name: '1'));
    c.add(LiquidMessage(type: LiquidMessageType.track, name: '2'));
    c.add(LiquidMessage(type: LiquidMessageType.track, name: '3'));
    expect(c.messages.map((m) => m.name), ['2', '3']);
  });
}
