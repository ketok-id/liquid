import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_go_router/liquid_go_router.dart';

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

  testWidgets('LiquidGoRouterBinding reports the matched path', (tester) async {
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
      routes: [
        GoRoute(path: '/', builder: (_, __) => const Text('home')),
        GoRoute(
          path: '/product/:id',
          builder: (_, __) => const Text('product'),
        ),
      ],
    );

    final binding = LiquidGoRouterBinding(liquid, router)..attach();

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    router.go('/product/42');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final names = fake.screens.map((m) => m.name).toList();
    // Dynamic segments are reported, unlike the name-based observer.
    expect(names, contains('/product/42'));
    // Consecutive duplicates are collapsed.
    expect(names.length, names.toSet().length);

    binding.detach();
    await liquid.dispose();
  });
}
