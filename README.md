# liquid

**Vendor-neutral analytics for Flutter.** Emit one typed event and let liquid
fan it out to every provider you configure — through a middleware pipeline and a
built-in, GDPR-style **consent gate**.

```dart
liquid.log(const CheckoutStarted(cartValue: 42));
// → Firebase, PostHog, Mixpanel … whichever the user has consented to.
```

## Why liquid?

The Flutter analytics ecosystem splits into two camps, and nobody bridges them:

- **Definition-layer tools** (e.g. `analytics_gen`) give you type-safe events,
  but you still hand-write every provider integration.
- **Router-layer tools** (e.g. Segment's `analytics_flutter`) give you a
  powerful destination pipeline, but couple you to one vendor's cloud and ship
  as a heavyweight dependency.

And **none** of them treat consent as a first-class concern — even though EU law
now requires explicit opt-in before analytics may be collected.

liquid combines all three:

| | Hand-rolled facade | `leancode_analytics` | Segment `analytics_flutter` | `analytics_gen` | **liquid** |
|---|:---:|:---:|:---:|:---:|:---:|
| Typed events, no build step | Manual | Manual | No | Codegen | Yes |
| Multi-provider fan-out | Yes | Yes | Yes | Yes | Yes |
| Middleware / transforms | No | No | Yes | Limited | Yes |
| **Built-in consent gate** | No | No | No | No | Yes |
| Vendor-neutral (no hub) | Yes | Yes | No | Yes | Yes |
| Batteries-included adapters | No | 2 | Several | No | Yes |
| Offline buffer / retry | No | No | Yes | No | Yes |
| Consent UI helpers | No | No | No | No | Yes |

## Architecture

```
 your app
    │  track() / log(TypedEvent) / screen() / identify()
    ▼
┌─────────────────────────────────────────────┐
│  LiquidMessage  (normalized envelope)        │
└─────────────────────────────────────────────┘
    │
    ▼  middleware pipeline (in order)
   GlobalContext → PiiRedactor → Sampler → …    ← drop or transform
    │
    ▼  consent gate
   opt-in? category decided?  ── unknown → buffer (replay on grant)
    │                         ── denied  → drop
    ▼  granted
   fan-out to capable + consented sinks
    │
    ├── liquid_firebase   (FirebaseSink)
    ├── liquid_posthog    (PostHogSink)
    ├── liquid_mixpanel   (MixpanelSink)
    ├── liquid_amplitude  (AmplitudeSink)
    ├── liquid_segment    (SegmentSink — one destination)
    └── … your own LiquidSink
```

## Packages (federated)

| Package | Status | Purpose |
|---|---|---|
| [`liquid_analytics`](packages/liquid_analytics) | 0.1.0 | Core: client, events, consent, middleware, sinks |
| [`liquid_firebase`](packages/liquid_firebase) | 0.1.0 | Firebase / GA4 adapter |
| [`liquid_posthog`](packages/liquid_posthog) | 0.1.0 | PostHog adapter (analytics, replay, flags) |
| [`liquid_mixpanel`](packages/liquid_mixpanel) | 0.1.0 | Mixpanel adapter (People, groups, opt-out) |
| [`liquid_amplitude`](packages/liquid_amplitude) | 0.1.0 | Amplitude adapter (groups, EU, opt-out) |
| [`liquid_segment`](packages/liquid_segment) | 0.1.0 | Segment as *one destination* (not a hub) |
| [`liquid_analytics_ui`](packages/liquid_analytics_ui) | 0.1.0 | Consent widgets, inspector, GoRouter helpers |
| [`liquid_codegen`](packages/liquid_codegen) | 0.1.0 | Optional YAML → typed `LiquidEvent` CLI |
| [`liquid_example`](examples/liquid_example) | demo | Runnable shop demo (consent, inspector, fan-out) |

Pull only the adapters you use — the core has no provider SDK dependencies.

## Example

```bash
flutter pub get
cd examples/liquid_example
flutter run
```

The demo uses fake sinks (no provider API keys). Accept consent, browse the
catalog, open the debug inspector, and watch events fan out by category.

## Roadmap

**M1 — Core (done):** event model, capability-based sinks, consent gate with
opt-in buffering/replay, middleware, navigator observer, test utilities.

**M2 — First adapters (done):** `liquid_firebase`, `liquid_posthog`,
`liquid_mixpanel`, `liquid_amplitude`, and `liquid_segment` (Segment as one
destination, not a hub). Each adapter owns its provider constraints via a pure,
tested mapper.

**M3 — Reliability (done):** offline delivery queue with exponential backoff
and optional JSON persistence; batch mode with count/timer flush policies;
app-lifecycle flush on background.

**M4 — DX (done):** GoRouter helper + path binding (`liquid_analytics_ui`), in-app event
inspector with DevTools timeline events, consent banner/sheet kit, optional
YAML → typed `LiquidEvent` codegen (`liquid_codegen`).

**Example + polish:** `examples/liquid_example` demo app, root LICENSE,
CHANGELOG, CONTRIBUTING.

## Development

This is a [Dart pub workspace](https://dart.dev/tools/pub/workspaces) driven by
[melos](https://melos.invertase.dev). One `pub get` at the root resolves every
package and links them to each other — no path dependencies.

```bash
flutter pub get                 # resolve the whole workspace
dart run melos run ci           # format-check + analyze + test, all packages
```

Individual steps:

```bash
dart run melos run analyze      # flutter analyze in every package
dart run melos run test         # flutter test where a test/ dir exists
dart run melos run format       # apply dart format across the repo
```

CI (`.github/workflows/ci.yml`) runs `melos run ci` on every push and PR,
pinned to Flutter 3.41.9.

MIT licensed.
