import 'package:go_router/go_router.dart';
import 'package:liquid_clarity/liquid_clarity.dart';
import 'package:liquid_go_router/liquid_go_router.dart';

import 'analytics/app_liquid.dart';
import 'screens/cart_screen.dart';
import 'screens/home_screen.dart';
import 'screens/payment_screen.dart';
import 'screens/product_screen.dart';
import 'screens/settings_screen.dart';
import 'shell.dart';

/// App router with liquid screen tracking via [LiquidGoRouterObserver].
GoRouter createRouter() {
  return GoRouter(
    initialLocation: '/',
    observers: [
      LiquidGoRouterObserver(AppLiquid.client),
      // Nothing on the payment page is recorded, masked or not.
      if (AppLiquid.clarity case final clarity?)
        ClarityRouteObserver.names(
          recorder: clarity,
          routeNames: {'payment'},
        ),
    ],
    routes: [
      // Full-screen, on the root navigator, so the observer above sees it.
      GoRoute(
        path: '/checkout/payment',
        name: 'payment',
        builder: (context, state) => const PaymentScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => ExampleShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: 'home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: '/product/:sku',
            name: 'product',
            builder: (context, state) {
              final sku = state.pathParameters['sku'] ?? 'unknown';
              return ProductScreen(sku: sku);
            },
          ),
          GoRoute(
            path: '/cart',
            name: 'cart',
            builder: (context, state) => const CartScreen(),
          ),
          GoRoute(
            path: '/settings',
            name: 'settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
    ],
  );
}
