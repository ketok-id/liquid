# Roadmap

Working plan for what happens after 0.2.0. Priorities are ordered; items within
a priority are not.

Last updated: 2026-07-27.

## Where things stand

**Shipped**

- **M1 — Core.** Event model, capability-based sinks, consent gate with opt-in
  buffering and replay, middleware pipeline, navigator observer, test utilities.
- **M2 — Adapters.** `liquid_firebase`, `liquid_posthog`, `liquid_mixpanel`,
  `liquid_amplitude`, `liquid_segment`. Each owns its provider's constraints in
  a pure, unit-tested mapper; Segment is one destination, not a hub.
- **M3 — Reliability.** Offline delivery queue with exponential backoff and
  optional JSON persistence, batch mode with count/timer flush policies,
  app-lifecycle flush on background.
- **M4 — DX.** Consent banner/sheet kit and in-app event inspector
  (`liquid_analytics_ui`), GoRouter observer and path binding
  (`liquid_go_router`), optional YAML → typed `LiquidEvent` codegen
  (`liquid_codegen`), runnable demo app, an example in every package.
- **0.1.1 — Correctness.** Consent is re-checked when the delivery queue
  drains; event order is preserved when middleware is asynchronous.
- **0.2.0 — Fail-safe defaults.** `ConsentPolicy.map` is an explicit allowlist,
  GoRouter helpers split into their own package, `PiiRedactor` recurses into
  nested maps and lists.

**Known-good baseline** — regressions against this should be treated as bugs:

| | |
|---|---|
| Tests | 40 passing across 9 packages |
| Analyzer | Clean, `strict-casts` + `strict-raw-types` + `public_member_api_docs` |
| pana | 160/160 on `liquid_analytics` |
| Publish | 0 warnings, all packages |

---

## P0 — Publish 0.2.0

Eight packages, **core first** — every other package requires
`liquid_analytics ^0.2.0` and cannot resolve until it exists. `liquid_codegen`
is unchanged at 0.1.1 and must be skipped; republishing an existing version
fails.

```
liquid_analytics        <- must land first
liquid_firebase   liquid_posthog   liquid_mixpanel
liquid_amplitude  liquid_segment   liquid_analytics_ui
liquid_go_router  <- claims a NEW package name, irreversible
```

Expect pana to report low scores for the dependents until the core is live;
that resolves itself and is not a real failure.

Until this ships, pub.dev users remain on 0.1.1 with fail-open consent routing
and top-level-only PII redaction.

## P1 — Finish the delivery engine (0.2.1, non-breaking)

The last four defects from the initial audit. None touch the public API, so
this is a patch release.

- **The 250 ms polling timer.** `DeliveryEngine.start()` installs a
  `Timer.periodic` for the life of the process — four wakeups a second in every
  app, even in the default non-batch config whose only policy is a 30 s timer.
  Flush policies already own timers; let them invoke a callback instead of
  setting a flag that something polls at 4 Hz.
- **`_persist()` per enqueue.** Every enqueue re-serializes the entire queue:
  O(n) per event, O(n²) across a burst of failures — precisely during the
  outage the offline queue exists to survive. Append incrementally, or debounce.
- **`flush()` drops concurrent calls.** `if (_flushing) return;` hands back a
  completed future, so `await liquid.flush()` can return before anything was
  flushed. Return the in-flight future instead. Matters most on the
  background-flush path, where the app may be about to die.
- **Pre-`init()` events.** `assert(_initialized)` is stripped in release, so
  events emitted early proceed silently — and `start()` then does
  `_queue..clear()..addAll(loaded)`, discarding them. Buffer them or guard
  properly.

Estimate: ~1 day. All four are testable in the existing suite.

## P2 — Prove the adapters work against real providers

**The highest-uncertainty item in the project.**

Everything verified so far is pure Dart. The mappers are well covered, but
`FirebaseSink.deliver()`, `MixpanelSink.deliver()` and their siblings have
never executed against a live backend. A wrong SDK signature, a value a vendor
rejects, or an `init()` ordering assumption would surface as a user's first-run
failure, not as a test failure.

1. Run `examples/liquid_example` against real Firebase, PostHog, Mixpanel,
   Amplitude and Segment projects.
2. Confirm events land in each dashboard — `track`, `screen`, `identify`,
   `group`, `alias`, `reset`.
3. Confirm `applyConsent` actually flips each vendor's opt-out state
   (Firebase Consent Mode, Mixpanel opt-in/out, Amplitude `setOptOut`).
4. Encode whatever is mechanizable as widget tests with mocked vendor clients.

Estimate: ~half a day of manual work. This is the difference between
"well-engineered" and "known to work."

## P3 — Guard what has been earned

- **pana in CI**, with a score threshold, so 160/160 cannot silently regress.
- **Dependency freshness.** `flutter pub outdated` currently reports 16
  packages held back by constraints. `go_router ^17` is the one to watch: a v18
  would strand `liquid_go_router` exactly the way it would have stranded the
  consent banner before the split.

Both are cheap, and both are the kind of thing that rots quietly.

## P4 — Harden the codegen

- `category` is interpolated directly into `ConsentCategory.${event.category}`
  with no validation against the enum, so a YAML typo emits uncompilable
  generated code rather than a parse error.
- Event names and property keys are interpolated into single-quoted string
  literals unescaped; a `'` or `$` in a name breaks or injects into the output.

Self-contained, no API change. Lowest priority only because codegen is optional
and likely the least-used package.

## P5 — Adoption

The technical story is strong and the pub.dev pages are in good shape; what is
missing is anyone knowing the project exists.

- A launch post (r/FlutterDev, Flutter Community) leading with the consent
  gate — the capability no other Flutter analytics library offers.
- An honest comparison against `analytics_gen` (definition layer) and Segment's
  `analytics_flutter` (router layer), showing where liquid overlaps and where
  it genuinely differs.

Best done **after P2**, so the first wave of users does not land on an
unverified integration path.

---

## Suggested order

**P0 → P1 → P2 → P3**, with P4 and P5 slotted opportunistically.

P2 before P1 is also defensible — unknown risk arguably outranks known,
bounded risk. P1 is placed first only because it is fast and self-contained,
while P2 needs provider accounts that may not be to hand.

## Deferred / not planned

- Splitting the inspector out of `liquid_analytics_ui`. It has no third-party
  dependency, so it costs consumers nothing to carry.
- Web and desktop as first-class targets. The core is platform-agnostic and
  pub.dev already reports support, but nothing has been verified there.
- A built-in consent persistence backend. Currently documented as a
  `ConsentPolicy.defaults` recipe; worth revisiting if users ask for it rather
  than pre-emptively adding a storage dependency.
