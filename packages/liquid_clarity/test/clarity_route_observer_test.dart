import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

import 'fake_clarity_client.dart';

void main() {
  late FakeClarityClient client;
  late ClarityRecorder recorder;
  final navigatorKey = GlobalKey<NavigatorState>();

  setUp(() {
    client = FakeClarityClient();
    recorder = fakeRecorder(client)
      ..applyConsent(replayGranted: true, adsGranted: false);
  });

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: [
        ClarityRouteObserver.names(
          recorder: recorder,
          routeNames: {'/payment'},
        ),
      ],
      routes: {
        '/': (_) => const Text('home'),
        '/payment': (_) => const Text('payment'),
      },
    ),
  );

  testWidgets('a sensitive page pauses recording until it is popped', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(recorder.isRecording, isTrue);

    navigatorKey.currentState!.pushNamed('/payment');
    await tester.pumpAndSettle();
    expect(recorder.isRecording, isFalse);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(recorder.isRecording, isTrue);
  });

  testWidgets('a dialog over a paused page does not resume recording', (
    tester,
  ) async {
    await pumpApp(tester);
    navigatorKey.currentState!.pushNamed('/payment');
    await tester.pumpAndSettle();

    showDialog<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => const Text('confirm'),
    );
    await tester.pumpAndSettle();
    expect(recorder.isRecording, isFalse);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(recorder.isRecording, isFalse, reason: 'still on the payment page');
  });

  testWidgets('replacing the sensitive page lifts the pause', (tester) async {
    await pumpApp(tester);
    navigatorKey.currentState!.pushNamed('/payment');
    await tester.pumpAndSettle();

    navigatorKey.currentState!.pushReplacementNamed('/');
    await tester.pumpAndSettle();
    expect(recorder.isRecording, isTrue);
  });
}
