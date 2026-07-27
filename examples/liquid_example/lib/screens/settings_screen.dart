import 'package:flutter/material.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';

import '../analytics/app_liquid.dart';

/// Identity, consent controls, and flush.
class SettingsScreen extends StatefulWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _userId = TextEditingController(text: 'user_demo');
  final _email = TextEditingController(text: 'ada@example.com');

  @override
  void dispose() {
    _userId.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final consent = AppLiquid.client.consent;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          Text('Identity', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _userId,
            decoration: const InputDecoration(
              labelText: 'User id',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _email,
            decoration: const InputDecoration(
              labelText: 'Email (redacted by middleware)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              AppLiquid.client.identify(_userId.text, {
                'email': _email.text,
                'plan': 'pro',
              });
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'identify emitted — email is scrubbed by PiiRedactor',
                  ),
                ),
              );
            },
            child: const Text('Identify user'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await AppLiquid.client.reset();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Session reset')),
                );
              }
            },
            child: const Text('Reset session'),
          ),
          const SizedBox(height: 24),
          Text('Consent', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: consent,
            builder: (context, _) {
              return Column(
                children: [
                  _ConsentTile(
                    label: 'Analytics',
                    status: consent.statusOf(ConsentCategory.analytics),
                    onGrant: () => consent.grant(ConsentCategory.analytics),
                    onDeny: () => consent.deny(ConsentCategory.analytics),
                  ),
                  _ConsentTile(
                    label: 'Marketing',
                    status: consent.statusOf(ConsentCategory.marketing),
                    onGrant: () => consent.grant(ConsentCategory.marketing),
                    onDeny: () => consent.deny(ConsentCategory.marketing),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              showLiquidConsentSheet(
                context: context,
                controller: consent,
              );
            },
            child: const Text('Open consent sheet'),
          ),
          const SizedBox(height: 24),
          Text('Delivery', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await AppLiquid.client.flush();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Flushed sinks + queue')),
                );
              }
            },
            child: const Text('Flush now'),
          ),
        ],
      ),
    );
  }
}

class _ConsentTile extends StatelessWidget {
  const _ConsentTile({
    required this.label,
    required this.status,
    required this.onGrant,
    required this.onDeny,
  });

  final String label;
  final ConsentStatus status;
  final VoidCallback onGrant;
  final VoidCallback onDeny;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(label),
        subtitle: Text('Status: ${status.name}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(onPressed: onDeny, child: const Text('Deny')),
            FilledButton(onPressed: onGrant, child: const Text('Grant')),
          ],
        ),
      ),
    );
  }
}
