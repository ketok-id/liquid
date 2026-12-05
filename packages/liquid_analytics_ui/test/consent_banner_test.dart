import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';

void main() {
  testWidgets('banner hides after accept', (tester) async {
    final controller = ConsentController(const ConsentPolicy());
    var accepted = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiquidConsentBanner(
            controller: controller,
            onAccept: () {
              accepted = true;
              controller.grant(ConsentCategory.analytics);
            },
            onReject: () => controller.deny(ConsentCategory.analytics),
          ),
        ),
      ),
    );

    expect(find.text('We use analytics'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    expect(accepted, isTrue);
    expect(find.text('We use analytics'), findsNothing);
  });

  testWidgets('consent sheet grants selected categories', (tester) async {
    final controller = ConsentController(const ConsentPolicy());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiquidConsentSheet(
            controller: controller,
            categories: const [
              ConsentCategory.analytics,
              ConsentCategory.marketing,
            ],
            onSave: () {},
          ),
        ),
      ),
    );

    // Enable analytics only.
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(
      controller.statusOf(ConsentCategory.analytics),
      ConsentStatus.granted,
    );
    expect(
      controller.statusOf(ConsentCategory.marketing),
      ConsentStatus.denied,
    );
  });

  testWidgets('consent sheet can offer session recording', (tester) async {
    final controller = ConsentController(const ConsentPolicy());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiquidConsentSheet(
            controller: controller,
            categories: const [
              ConsentCategory.analytics,
              ConsentCategory.sessionReplay,
            ],
            onSave: () {},
          ),
        ),
      ),
    );

    expect(find.text('Session recording'), findsOneWidget);

    // Enable recording only.
    await tester.tap(find.byType(Switch).last);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(
      controller.statusOf(ConsentCategory.sessionReplay),
      ConsentStatus.granted,
    );
    expect(
      controller.statusOf(ConsentCategory.analytics),
      ConsentStatus.denied,
    );
  });

  testWidgets('consent sheet hides session recording by default',
      (tester) async {
    final controller = ConsentController(const ConsentPolicy());

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showLiquidConsentSheet(
              context: context,
              controller: controller,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Session recording'), findsNothing);
  });
}
