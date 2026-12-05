import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

import 'analytics/app_liquid.dart';

/// App chrome: bottom nav, consent banner, debug inspector.
class ExampleShell extends StatelessWidget {
  /// Creates the shell.
  const ExampleShell({super.key, required this.child});

  /// Nested page content from GoRouter.
  final Widget child;

  int _indexFor(String location) {
    if (location.startsWith('/cart')) return 1;
    if (location.startsWith('/settings')) return 2;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final index = _indexFor(location);

    return Scaffold(
      body: Stack(
        children: [
          child,
          Align(
            alignment: Alignment.bottomCenter,
            child: LiquidConsentBanner(
              controller: AppLiquid.client.consent,
              title: 'Analytics consent',
              message:
                  'This demo buffers events until you accept. Reject to drop '
                  'analytics; marketing events need a separate decision in '
                  'Settings.',
              acceptLabel: 'Accept analytics',
              rejectLabel: 'Reject',
              onAccept: () {
                AppLiquid.client.consent.grant(ConsentCategory.analytics);
              },
              onReject: () {
                AppLiquid.client.consent.deny(ConsentCategory.analytics);
              },
            ),
          ),
          // The inspector shows raw event payloads; keep it out of
          // session recordings.
          if (kDebugMode)
            ClarityMask(
              child: LiquidInspector(
                controller: AppLiquid.recording.controller,
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          switch (i) {
            case 0:
              context.goNamed('home');
            case 1:
              context.goNamed('cart');
            case 2:
              context.goNamed('settings');
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: 'Shop',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_cart_outlined),
            selectedIcon: Icon(Icons.shopping_cart),
            label: 'Cart',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
