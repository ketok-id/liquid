# liquid_example

Interactive demo for the [liquid](../../README.md) monorepo.

For the full install/bootstrap guide (including **persisting consent**), see
**[Getting started](../../README.md#getting-started)** in the repository root.

Shows:

- typed events (`LiquidEvent`)
- consent gate + banner / settings sheet (`liquid_analytics_ui`)
- multi-sink fan-out with category mapping (fake sinks, no API keys)
- middleware (`GlobalContext`, `PiiRedactor`)
- GoRouter screen tracking (`LiquidGoRouterObserver`)
- debug event inspector (`RecordingSink` + `LiquidInspector`)
- optional **real provider sinks** for [provider verification](../../docs/PROVIDER_VERIFICATION.md)

## Run (demo, no keys)

From the repo root:

```bash
flutter pub get
cd examples/liquid_example
flutter run
```

## Run (real providers)

Pass only the keys you have. Empty defines are ignored.

```bash
flutter run -d <device_id> \
  --dart-define=LIQUID_POSTHOG_API_KEY=phc_... \
  --dart-define=LIQUID_POSTHOG_HOST=https://us.i.posthog.com \
  --dart-define=LIQUID_MIXPANEL_TOKEN=... \
  --dart-define=LIQUID_AMPLITUDE_API_KEY=... \
  --dart-define=LIQUID_SEGMENT_WRITE_KEY=... \
  --dart-define=LIQUID_CLARITY_PROJECT_ID=...
```

Prefer a physical device. On launch, look for
`[liquid_example] real providers: …` in the console. Settings → **Provider
verification** has buttons for each message type and the high-risk mapping
cases.

Firebase needs platform config files and is not dart-define driven; see
`docs/PROVIDER_VERIFICATION.md`.

Clarity (session replay) does not record until you grant **Session
recording** in Settings, separately from analytics. Cart > **Enter payment
details** opens a page where recording is paused. The Clarity card in Settings
shows whether it is recording and the current session URL.

## What to try

1. Open the app — analytics events stay buffered until you accept consent.
2. Browse products, add to cart, start checkout.
3. Grant analytics; watch `analytics_log` counts and the inspector (debug FAB).
4. Tap the promo button, then grant marketing in Settings.
5. Identify with an email — middleware redacts `email` before delivery.
6. Use **Flush now** and **Reset session** on Settings.
7. With real keys: grant consent, fire verification buttons, confirm dashboards.
