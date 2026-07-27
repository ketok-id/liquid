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

## Run

From the repo root:

```bash
flutter pub get
cd examples/liquid_example
flutter run
```

## What to try

1. Open the app — analytics events stay buffered until you accept consent.
2. Browse products, add to cart, start checkout.
3. Grant analytics; watch `analytics_log` counts and the inspector (debug FAB).
4. Tap the promo button, then grant marketing in Settings.
5. Identify with an email — middleware redacts `email` before delivery.
6. Use **Flush now** and **Reset session** on Settings.

Production adapters (`liquid_firebase`, `liquid_posthog`, …) are not wired here
so the demo runs without provider accounts. Swap `FakeSink`s for real sinks the
same way the package READMEs describe.
