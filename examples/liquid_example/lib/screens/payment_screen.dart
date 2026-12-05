import 'package:flutter/material.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

import '../analytics/app_liquid.dart';

/// A sensitive page. `ClarityRouteObserver` pauses session recording while it
/// is shown, so it should appear as a gap in the Clarity recording.
class PaymentScreen extends StatelessWidget {
  /// Creates the payment screen.
  const PaymentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payment')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Session recording is paused on this page. Text fields are also '
            'masked by Clarity in every masking mode, and the cardholder name '
            'is wrapped in ClarityMask, as a second and third line of defence.',
          ),
          const SizedBox(height: 16),
          const ClarityMask(
            child: Text('Cardholder: Ada Lovelace'),
          ),
          const SizedBox(height: 12),
          const TextField(
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Card number',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              AppLiquid.client.track('payment_submitted');
              Navigator.of(context).pop();
            },
            child: const Text('Pay'),
          ),
        ],
      ),
    );
  }
}
