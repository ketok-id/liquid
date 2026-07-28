import 'dart:async';

import 'package:flutter/material.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

import '../analytics/app_liquid.dart';

/// Live counters for the demo sinks.
class SinkStats extends StatefulWidget {
  /// Creates the stats panel.
  const SinkStats({super.key});

  @override
  State<SinkStats> createState() => _SinkStatsState();
}

class _SinkStatsState extends State<SinkStats> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    AppLiquid.client.consent.addListener(_refresh);
    AppLiquid.recording.controller.addListener(_refresh);
    _poll =
        Timer.periodic(const Duration(milliseconds: 400), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    AppLiquid.client.consent.removeListener(_refresh);
    AppLiquid.recording.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final analytics = AppLiquid.analyticsLog.messages.length;
    final marketing = AppLiquid.marketingLog.messages.length;
    final buffered = AppLiquid.client.bufferedCount;
    final pending = AppLiquid.client.pendingDeliveryCount;
    final status = AppLiquid.client.consent.statusOf(ConsentCategory.analytics);

    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pipeline snapshot',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Text('Analytics consent: ${status.name}'),
            Text('Consent buffer: $buffered'),
            Text('Offline/retry queue: $pending'),
            Text('analytics_log deliveries: $analytics'),
            Text('marketing_log deliveries: $marketing'),
            Text(
              'inspector buffer: ${AppLiquid.recording.controller.length}',
            ),
            Text(
              'real providers: ${AppLiquid.activeProviderIds.isEmpty ? 'none' : AppLiquid.activeProviderIds.join(', ')}',
            ),
          ],
        ),
      ),
    );
  }
}
