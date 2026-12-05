import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../analytics/app_liquid.dart';
import '../analytics/events.dart';

/// Cart screen that fires checkout events.
class CartScreen extends StatelessWidget {
  /// Creates the cart screen.
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cart')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Checkout demo',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Starting checkout logs a typed CheckoutStarted event and fans '
              'it out to consented analytics sinks.',
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: () {
                AppLiquid.client.log(
                  const CheckoutStarted(cartValue: 58.0, itemCount: 2),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('checkout_started emitted')),
                );
              },
              icon: const Icon(Icons.payment),
              label: const Text('Start checkout (\$58)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.pushNamed('payment'),
              icon: const Icon(Icons.lock_outline),
              label: const Text('Enter payment details'),
            ),
          ],
        ),
      ),
    );
  }
}
