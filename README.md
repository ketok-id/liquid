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
    ├── liquid_clarity    (ClaritySink — session replay, own consent)
    └── … your own LiquidSink
```

## Packages (federated)

| Package | Status | Purpose |
|---|---|---|
| [`liquid_analytics`](packages/liquid_analytics) | 0.2.2 | Core: client, events, consent, middleware, sinks |
| [`liquid_firebase`](packages/liquid_firebase) | 0.2.0 | Firebase / GA4 adapter |
| [`liquid_posthog`](packages/liquid_posthog) | 0.2.0 | PostHog adapter (analytics, replay, flags) |
| [`liquid_mixpanel`](packages/liquid_mixpanel) | 0.2.0 | Mixpanel adapter (People, groups, opt-out) |
| [`liquid_amplitude`](packages/liquid_amplitude) | 0.2.0 | Amplitude adapter (groups, EU, opt-out) |
| [`liquid_segment`](packages/liquid_segment) | 0.2.0 | Segment as *one destination* (not a hub) |
| [`liquid_clarity`](packages/liquid_clarity) | 0.1.0 (unreleased) | Microsoft Clarity session replay, started only on a `sessionReplay` grant |
| [`liquid_analytics_ui`](packages/liquid_analytics_ui) | 0.2.0 | Consent banner/sheet widgets + event inspector |
| [`liquid_go_router`](packages/liquid_go_router) | 0.2.0 | GoRouter screen tracking (separate, so the UI kit stays go_router-free) |
| [`liquid_codegen`](packages/liquid_codegen) | 0.1.3 | Optional YAML → typed `LiquidEvent` CLI |
| [`liquid_example`](examples/liquid_example) | demo | Runnable shop demo (consent, inspector, fan-out) |

Pull only the adapters you use — the core has no provider SDK dependencies.

## Getting started

### 1. Add dependencies

```yaml
dependencies:
  liquid_analytics: ^0.2.0
  # Pick only the adapters you need:
  liquid_firebase: ^0.2.0
  liquid_posthog: ^0.2.0
  # Optional UI helpers (consent banner, sheet, inspector):
  liquid_analytics_ui: ^0.2.0
  # Optional GoRouter screen tracking (pulls in go_router):
  # liquid_go_router: ^0.2.0
  # Optional typed-event codegen (dev only):
  # liquid_codegen: ^0.1.0
```

### 2. Create and initialize the client

Call `init()` once before tracking (typically in `main` after
`WidgetsFlutterBinding.ensureInitialized()`).

```dart
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_firebase/liquid_firebase.dart';
import 'package:liquid_posthog/liquid_posthog.dart';

late final Liquid liquid;

Future<void> setupAnalytics({
  Map<ConsentCategory, ConsentStatus> storedConsent = const {},
}) async {
  liquid = Liquid(
    sinks: [
      FirebaseSink(), // requires Firebase.initializeApp first
      PostHogSink(apiKey: const String.fromEnvironment('POSTHOG_KEY')),
    ],
    middleware: [
      GlobalContext({'app_version': '1.0.0'}),
      PiiRedactor(fields: {'email', 'phone'}),
    ],
    consent: ConsentPolicy(
      requireOptIn: true, // buffer until the user opts in (default)
      map: {
        ConsentCategory.analytics: ['firebase', 'posthog'],
        ConsentCategory.marketing: ['posthog'],
      },
      // Seed from disk so a returning user is not asked every launch:
      defaults: storedConsent,
    ),
  );
  await liquid.init();
}
```

### 3. Collect consent (and persist it)

liquid does **not** write preferences for you. Persist grants/denials yourself
(e.g. `shared_preferences`), then seed `ConsentPolicy.defaults` on the next
launch.

```dart
import 'package:shared_preferences/shared_preferences.dart';

const _prefix = 'liquid_consent_';

Future<Map<ConsentCategory, ConsentStatus>> loadConsent() async {
  final prefs = await SharedPreferences.getInstance();
  final out = <ConsentCategory, ConsentStatus>{};
  for (final category in ConsentCategory.values) {
    if (category == ConsentCategory.necessary) continue;
    final raw = prefs.getString('$_prefix${category.name}');
    if (raw == null) continue;
    out[category] = ConsentStatus.values.byName(raw);
  }
  return out;
}

Future<void> saveConsent(ConsentCategory category, ConsentStatus status) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('$_prefix${category.name}', status.name);
}

// When the user decides:
void onAcceptAnalytics() {
  liquid.consent.grant(ConsentCategory.analytics);
  saveConsent(ConsentCategory.analytics, ConsentStatus.granted);
}

void onRejectAnalytics() {
  liquid.consent.deny(ConsentCategory.analytics);
  saveConsent(ConsentCategory.analytics, ConsentStatus.denied);
}
```

With `liquid_analytics_ui`:

```dart
LiquidConsentBanner(
  controller: liquid.consent,
  onAccept: onAcceptAnalytics,
  onReject: onRejectAnalytics,
);
```

Until analytics is **granted**, events stay in the **consent buffer** and
**replay** on grant. **Denied** categories drop events.

### 4. Track events

```dart
// String API
liquid.track('button_tapped', {'id': 'buy'});

// Typed events (recommended)
class CheckoutStarted extends LiquidEvent {
  const CheckoutStarted({required this.cartValue});
  final double cartValue;
  @override
  String get name => 'checkout_started';
  @override
  Map<String, Object?> get properties => {'cart_value': cartValue};
}

liquid.log(const CheckoutStarted(cartValue: 42));

// Identity & navigation
liquid.identify('user_123', {'plan': 'pro'});
liquid.screen('Home');

// Logout
await liquid.reset();
await liquid.flush();
```

### 5. Screen tracking

```dart
// Navigator 1.0
MaterialApp(
  navigatorObservers: [LiquidNavigatorObserver(liquid)],
  // ...
);

// GoRouter (liquid_go_router)
GoRouter(
  observers: [LiquidGoRouterObserver(liquid)],
  routes: [ /* ... */ ],
);
```

### 6. Bootstrap in `main`

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // await Firebase.initializeApp(...); // if using liquid_firebase
  final stored = await loadConsent();
  await setupAnalytics(storedConsent: stored);
  runApp(MyApp());
}
```

### Full demo

```bash
git clone https://github.com/ketok-id/liquid
cd liquid && flutter pub get
cd examples/liquid_example && flutter run
```

The demo uses fake sinks (no provider API keys): consent banner, typed events,
category fan-out, PII redaction, GoRouter screens, and the debug inspector.

## Roadmap

**Shipped**

- **M1 — Core:** event model, capability-based sinks, consent gate with opt-in
  buffering/replay, middleware, navigator observer, test utilities.
- **M2 — Adapters:** `liquid_firebase`, `liquid_posthog`, `liquid_mixpanel`,
  `liquid_amplitude`, `liquid_segment` (Segment as one destination, not a hub).
  Each adapter owns its provider constraints via a pure, tested mapper.
- **M3 — Reliability:** offline delivery queue with exponential backoff and
  optional JSON persistence; batch mode with count/timer flush policies;
  app-lifecycle flush on background.
- **M4 — DX:** consent banner/sheet kit and in-app event inspector with
  DevTools timeline events (`liquid_analytics_ui`), GoRouter observer and path
  binding (`liquid_go_router`), optional YAML → typed `LiquidEvent` codegen
  (`liquid_codegen`), runnable demo app.
- **0.1.1:** consent re-checked when the delivery queue drains; event order
  preserved with asynchronous middleware.
- **0.2.0:** `ConsentPolicy.map` is an explicit allowlist, GoRouter helpers
  split out, `PiiRedactor` recurses into nested data.

**Next:** see [`docs/ROADMAP.md`](docs/ROADMAP.md) — delivery engine hardening,
real-provider verification, and CI score gating.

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
