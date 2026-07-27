import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('LiquidGoRouterObserver reports named routes', (tester) async {
    final fake = FakeSink();
    final liquid = Liquid(
      sinks: [fake],
      consent: ConsentPolicy.allowAll,
      delivery: const DeliveryOptions(
        flushOnBackground: false,
        flushPolicies: [],
        retryInterval: Duration(hours: 1),
      ),
    );
    await liquid.init();

    final router = GoRouter(
      initialLocation: '/',
      observers: [LiquidGoRouterObserver(liquid)],
      routes: [
        GoRoute(
          path: '/',
          name: 'home',
          builder: (_, __) => const Text('home'),
        ),
        GoRoute(
          path: '/cart',
          name: 'cart',
          builder: (_, __) => const Text('cart'),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    // Avoid pumpAndSettle — GoRouter can leave transient frames pending.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('home'), findsOneWidget);

    router.go('/cart');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('cart'), findsOneWidget);

    // Allow async liquid delivery to complete.
    await tester.pump(const Duration(milliseconds: 50));

    final screenNames = fake.screens.map((m) => m.name).toList();
    expect(screenNames, contains('home'));
    expect(screenNames, contains('cart'));

    await liquid.dispose();
  });
}
