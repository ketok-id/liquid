import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../analytics/app_liquid.dart';
import '../analytics/events.dart';

/// Product detail with add-to-cart tracking.
class ProductScreen extends StatelessWidget {
  /// Creates a product screen for [sku].
  const ProductScreen({super.key, required this.sku});

  /// Product SKU from the route.
  final String sku;

  static const _catalog = {
    'mug-01': (name: 'Ceramic mug', price: 12.0),
    'tee-02': (name: 'Logo tee', price: 28.0),
    'bag-03': (name: 'Tote bag', price: 18.0),
  };

  @override
  Widget build(BuildContext context) {
    final product = _catalog[sku] ?? (name: 'Unknown', price: 0.0);

    return Scaffold(
      appBar: AppBar(title: Text(product.name)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(product.name,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('SKU $sku'),
            Text('\$${product.price.toStringAsFixed(2)}'),
            const Spacer(),
            FilledButton.icon(
              onPressed: () {
                AppLiquid.client.log(
                  ProductAdded(sku: sku, price: product.price),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Added ${product.name} (tracked)')),
                );
                context.goNamed('cart');
              },
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('Add to cart'),
            ),
          ],
        ),
      ),
    );
  }
}
