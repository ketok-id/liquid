import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../analytics/app_liquid.dart';
import '../analytics/events.dart';
import '../widgets/sink_stats.dart';

/// Catalog home with sample products and live sink counters.
class HomeScreen extends StatelessWidget {
  /// Creates the home screen.
  const HomeScreen({super.key});

  static const _products = [
    (sku: 'mug-01', name: 'Ceramic mug', price: 12.0),
    (sku: 'tee-02', name: 'Logo tee', price: 28.0),
    (sku: 'bag-03', name: 'Tote bag', price: 18.0),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('liquid shop')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          Text(
            'Demo store',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Tap a product to emit typed events. Grant consent to deliver; '
            'open the inspector (debug) to inspect the pipeline.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          const SinkStats(),
          const SizedBox(height: 16),
          ..._products.map((p) {
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                title: Text(p.name),
                subtitle: Text('${p.sku} · \$${p.price.toStringAsFixed(2)}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  AppLiquid.client.log(
                    ProductViewed(sku: p.sku, productName: p.name),
                  );
                  context.goNamed(
                    'product',
                    pathParameters: {'sku': p.sku},
                    extra: p,
                  );
                },
              ),
            );
          }),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              AppLiquid.client.log(const PromoTapped(campaign: 'spring_sale'));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Promo event emitted (marketing category). '
                    'Grant marketing in Settings to deliver it.',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('Tap promo (marketing)'),
          ),
        ],
      ),
    );
  }
}
