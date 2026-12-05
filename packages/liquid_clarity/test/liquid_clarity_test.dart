import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

import 'fake_clarity_client.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => count++),
    child: Text('count $count', textDirection: TextDirection.ltr),
  );
}

void main() {
  late FakeClarityClient client;
  late ClarityRecorder recorder;
  late ConsentController consent;

  setUp(() {
    client = FakeClarityClient();
    recorder = fakeRecorder(client);
    consent = ConsentController(const ConsentPolicy());
  });

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    LiquidClarity(
      recorder: recorder,
      consent: consent,
      child: const MaterialApp(home: _Counter()),
    ),
  );

  testWidgets('without a replay grant Clarity is not in the tree', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byType(FakeClarityRoot), findsNothing);
    expect(client.calls, isEmpty);
  });

  testWidgets('a grant inserts Clarity without losing app state', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('count 0'));
    await tester.pump();

    consent.grant(ConsentCategory.sessionReplay);
    await tester.pump();

    expect(find.byType(FakeClarityRoot), findsOneWidget);
    expect(find.text('count 1'), findsOneWidget);
    expect(client.calls, contains('wrap'));
  });

  testWidgets('a revocation pauses but keeps the app intact', (tester) async {
    consent.grant(ConsentCategory.sessionReplay);
    await pumpApp(tester);
    client.calls.clear();

    consent.deny(ConsentCategory.sessionReplay);
    await tester.pump();

    expect(client.calls, contains('pause'));
    expect(recorder.isRecording, isFalse);
    expect(find.text('count 0'), findsOneWidget);
  });

  testWidgets(
    'end to end: liquid screens reach Clarity only with both grants',
    (tester) async {
      final sink = ClaritySink(recorder: recorder);
      final liquid = Liquid(
        sinks: [sink],
        consent: const ConsentPolicy(
          bufferUntilDecision: false,
          map: {
            ConsentCategory.analytics: ['clarity'],
          },
        ),
      );
      await liquid.init();
      consent = liquid.consent;
      await pumpApp(tester);

      liquid.consent.grant(ConsentCategory.analytics);
      await tester.runAsync(() async => liquid.screen('home'));
      await tester.runAsync(liquid.flush);
      expect(client.calls, isEmpty, reason: 'no replay grant yet');

      liquid.consent.grant(ConsentCategory.sessionReplay);
      await tester.pump();
      await tester.runAsync(() async => liquid.screen('settings'));
      await tester.runAsync(liquid.flush);

      expect(client.calls, contains('screen(home)'));
      expect(client.calls.last, 'screen(settings)');
      await tester.runAsync(liquid.dispose);
    },
  );
}
