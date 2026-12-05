import 'package:flutter/material.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

import '../analytics/app_liquid.dart';

/// Identity, consent controls, provider verification actions, and flush.
class SettingsScreen extends StatefulWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _userId = TextEditingController(text: 'user_demo');
  final _email = TextEditingController(text: 'ada@example.com');
  final _groupId = TextEditingController(text: 'acme_inc');

  @override
  void dispose() {
    _userId.dispose();
    _email.dispose();
    _groupId.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final consent = AppLiquid.client.consent;
    final providers = AppLiquid.activeProviderIds;
    final providersLabel =
        providers.isEmpty ? 'fake sinks only' : providers.join(', ');

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          Text('Identity', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          // Shown masked in Clarity recordings in every masking mode.
          const ClarityMask(
            child: Card(
              child: ListTile(
                leading: Icon(Icons.person_outline),
                title: Text('Ada Lovelace'),
                subtitle: Text('ada@example.com'),
              ),
            ),
          ),
          const SizedBox(height: 12),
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
              _snack('identify emitted — email is scrubbed by PiiRedactor');
            },
            child: const Text('Identify user'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await AppLiquid.client.reset();
              _snack('Session reset');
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
                  _ConsentTile(
                    label: AppLiquid.clarity == null
                        ? 'Session recording (Clarity not configured)'
                        : 'Session recording',
                    status: consent.statusOf(ConsentCategory.sessionReplay),
                    onGrant: () => consent.grant(ConsentCategory.sessionReplay),
                    onDeny: () => consent.deny(ConsentCategory.sessionReplay),
                  ),
                  if (AppLiquid.clarity case final clarity?)
                    _ClarityStatus(recorder: clarity),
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
                categories: const [
                  ConsentCategory.analytics,
                  ConsentCategory.marketing,
                  ConsentCategory.personalization,
                  ConsentCategory.sessionReplay,
                ],
              );
            },
            child: const Text('Open consent sheet'),
          ),
          const SizedBox(height: 24),
          Text(
            'Provider verification',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Active real sinks: $providersLabel. '
            'Grant analytics, emit each action, then confirm in the provider '
            'dashboard. See docs/PROVIDER_VERIFICATION.md.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _groupId,
            decoration: const InputDecoration(
              labelText: 'Group id',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () {
                  AppLiquid.client.track(
                    'Checkout Started!',
                    {
                      'cart_value': 42.0,
                      'nested': {'sku': 'mug-01', 'qty': 1},
                      'items': ['sku_1', 'sku_2'],
                    },
                  );
                  _snack(
                    'track: Checkout Started! (Firebase sanitization case)',
                  );
                },
                child: const Text('Track (sanitize case)'),
              ),
              OutlinedButton(
                onPressed: () {
                  AppLiquid.client.screen(
                    'Cart',
                    {'source': 'settings_verification'},
                  );
                  _snack(
                    'screen: Cart (Mixpanel/Amplitude -> Screen Viewed)',
                  );
                },
                child: const Text('Screen'),
              ),
              OutlinedButton(
                onPressed: () {
                  // Long trait name exercises Firebase 24-char property limit
                  // when that sink is present; other providers accept it.
                  AppLiquid.client.identify(_userId.text, {
                    'email': _email.text,
                    'plan': 'pro',
                    'very_long_user_property_name_xyz': 'truncated',
                  });
                  _snack('identify + long trait name');
                },
                child: const Text('Identify (long trait)'),
              ),
              OutlinedButton(
                onPressed: () {
                  AppLiquid.client.group(
                    _groupId.text,
                    {'seats': 40, 'tier': 'pro'},
                  );
                  _snack(
                    'group: ${_groupId.text} (type/key = company)',
                  );
                },
                child: const Text('Group'),
              ),
              OutlinedButton(
                onPressed: () {
                  // Alias after an anonymous session — Mixpanel needs a prior
                  // distinct id (anonymous) before alias merges identities.
                  AppLiquid.client.alias(_userId.text);
                  _snack('alias -> ${_userId.text}');
                },
                child: const Text('Alias'),
              ),
              OutlinedButton(
                onPressed: () async {
                  await AppLiquid.client.reset();
                  _snack('reset');
                },
                child: const Text('Reset'),
              ),
              OutlinedButton(
                onPressed: () {
                  // Segment reserved trait keys should land as Spec fields.
                  AppLiquid.client.identify(_userId.text, {
                    'email': _email.text,
                    'name': 'Ada Lovelace',
                    'phone': '+1-555-0100',
                    'plan': 'pro',
                  });
                  _snack('identify with Segment reserved traits');
                },
                child: const Text('Identify (Segment traits)'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Delivery', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await AppLiquid.client.flush();
              _snack('Flushed sinks + queue');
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

/// Live Clarity recorder state, for checking the dashboard against the app.
class _ClarityStatus extends StatelessWidget {
  const _ClarityStatus({required this.recorder});

  final ClarityRecorder recorder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) {
        final state = !recorder.isStarted
            ? 'not started'
            : recorder.isRecording
                ? 'recording'
                : 'paused';
        return Card(
          child: ListTile(
            leading: const Icon(Icons.videocam_outlined),
            title: Text('Clarity: $state'),
            subtitle: SelectableText(
              recorder.sessionUrl ?? 'No session URL yet',
            ),
          ),
        );
      },
    );
  }
}
