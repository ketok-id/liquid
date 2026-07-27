# Changelog

All notable changes to this monorepo are documented in this file.

## 0.1.0

### Core (`liquid_analytics`)

- Typed events, middleware pipeline, consent gate with buffer/replay
- Offline delivery queue with exponential backoff and optional persistence
- Batch mode with count/timer flush policies; lifecycle flush

### Adapters

- `liquid_firebase`, `liquid_posthog`, `liquid_mixpanel`, `liquid_amplitude`,
  `liquid_segment`

### DX

- `liquid_analytics_ui` — consent banner/sheet, GoRouter helpers, event inspector
- `liquid_codegen` — YAML to typed `LiquidEvent` CLI
- `examples/liquid_example` — interactive demo app
