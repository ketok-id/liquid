import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_example/analytics/app_liquid.dart';
import 'package:liquid_example/main.dart';

// Its own file: AppLiquid.client can only be initialized once per isolate.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('session recording has its own consent, and payment opens',
      (tester) async {
    await AppLiquid.init();
    addTearDown(() async {
      await AppLiquid.dispose();
    });

    // The home screen polls sink stats on a periodic timer, so the tree
    // never settles; pump fixed durations instead of pumpAndSettle.
    // GoRouter resolves a navigation asynchronously, so it takes a few
    // frames to land.
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(const LiquidExampleApp());
    await tester.pump();

    await tester.tap(find.text('Settings'));
    await settle();

    final tile = find.text('Session recording (Clarity not configured)');
    // Not scrollUntilVisible: it ends in pumpAndSettle.
    await tester.dragUntilVisible(
      tile,
      find.ancestor(of: find.text('Identity'), matching: find.byType(ListView)),
      const Offset(0, -200),
    );
    await settle();
    final grant = find.descendant(
      of: find.ancestor(of: tile, matching: find.byType(ListTile)),
      matching: find.text('Grant'),
    );
    await tester.tap(grant);
    await tester.pump();

    final consent = AppLiquid.client.consent;
    expect(
      consent.statusOf(ConsentCategory.sessionReplay),
      ConsentStatus.granted,
    );
    expect(
      consent.statusOf(ConsentCategory.analytics),
      ConsentStatus.unknown,
      reason: 'recording consent does not imply analytics',
    );

    // Decide analytics so the consent banner no longer covers the cart.
    consent.grant(ConsentCategory.analytics);
    await settle();

    await tester.tap(find.text('Cart'));
    await settle();
    await tester.tap(find.text('Enter payment details'));
    await settle();
    expect(find.text('Card number'), findsOneWidget);
  });
}
