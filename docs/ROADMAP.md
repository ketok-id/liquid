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
  nested maps and lists. Published 2026-07-27.
- **Sink coverage.** Every adapter's `deliver()`, `init()` and `applyConsent()`
  tested against a compiler-checked fake vendor client.
- **0.2.1 — Delivery engine.** Event-loss-during-flush fix, re-entrant
  `flush()`, no polling timer, debounced persistence, pre-`init()` events kept.
- **0.2.2 / codegen 0.1.2 — Security pass.** A truncated or version-skewed
  queue store no longer throws out of `Liquid.init()` (it was a permanent
  startup failure, since nothing rewrites the bad blob). Revoking consent now
  evicts matching entries from the queue and the store immediately instead of
  retaining them until some later drain. `PiiRedactor` also scrubs `context`,
  which is persisted even though no bundled sink forwards it. `DebugSink` is
  silent in release builds unless explicitly enabled — **a behaviour change**
  for anyone who was relying on it shipping. `JsonDeliveryStore` documents
  atomic writes and backup exclusion. Codegen input is validated (P4).

**Known-good baseline** — regressions against this should be treated as bugs:

| | |
|---|---|
| Tests | 144 passing across 9 packages |
| Analyzer | Clean, `strict-casts` + `strict-raw-types` + `public_member_api_docs` |
| pana | 160/160 on six packages; 150/160 on three (see below) |
| Publish | 0 warnings, all packages |

---

## P0 — Publish 0.2.0 — DONE

All nine packages live on pub.dev: eight at 0.2.0, `liquid_codegen` at 0.1.1
(no core dependency, nothing changed). `liquid_go_router` claimed as a new
name under the `ketok.id` publisher.

## P1 — Finish the delivery engine — DONE (0.2.1)

All four audit items fixed, plus one bug found along the way:

- **Event loss during a flush** (not in the original audit). `_drainQueue`
  rebuilt the queue from a snapshot, discarding anything enqueued while it
  awaited a slow sink. Found by the concurrent-flush test; the most significant
  fix in the release.
- `flush()` no longer no-ops when called concurrently — it schedules one
  follow-up pass that every mid-flush caller shares.
- The 250 ms policy poll is gone; `FlushPolicy.shouldFlush` is a notifying
  setter, so policies wake the engine directly. Backward compatible with custom
  policies that assign it.
- Queue writes are debounced via `DeliveryOptions.persistDebounce`
  (default 200 ms, `Duration.zero` restores write-through). Always written on
  flush and dispose.
- `start()` merges stored entries ahead of anything queued pre-`init()` instead
  of replacing them.

## P2 — Prove the adapters work against real providers

**Automated half: done.** Every sink now has tests that inject a fake vendor
client declared `implements <VendorType>`, so the compiler checks each override
against the real SDK signature while the assertions check the mapping. This
covers `deliver()` for every advertised message type, `init()` wiring, and
`applyConsent`. Test count went 40 → 121.

**Harness half: done.** `examples/liquid_example` optionally constructs
PostHog / Mixpanel / Amplitude / Segment sinks from `--dart-define` keys
(no secrets in the tree), persists the offline queue with
`JsonDeliveryStore`, and exposes Settings → **Provider verification**
buttons for each message type and the high-risk mapping cases. Firebase still
needs a configured Firebase app (platform files + `initializeApp`) and is
documented separately.

**Manual half: outstanding.** Nothing past the vendor SDK's Dart boundary is
proven — whether the provider's backend accepts the payload, whether events
appear in the dashboard under the expected names, and whether `applyConsent`
genuinely stops collection at the vendor. That needs real projects and a
device; tick the matrix in [PROVIDER_VERIFICATION.md](PROVIDER_VERIFICATION.md).

Estimate: ~half a day, one-time per provider, worth repeating on major SDK
upgrades.

## P3 — Guard what has been earned — DONE

- **pana in CI.** `score.yml` runs pana per package against a points-lost
  threshold, on every push to main and weekly, so the score cannot regress
  silently. It is kept out of the main CI workflow because pana resolves and
  analyzes each package separately, which is far slower than format/analyze/test.
- **Dependency freshness.** Dependabot watches every workspace pubspec and the
  GitHub actions, grouping routine dev-tooling bumps into a single PR.
  `go_router` remains the one to watch: a v18 would strand `liquid_go_router`
  exactly the way it would have stranded the consent banner before the split.

## P4 — Harden the codegen — DONE

Both items closed, and the validation was widened slightly along the way.

- `parseEventSchema` now rejects an unknown `category` by name, listing the
  valid ones, instead of emitting `ConsentCategory.<typo>` for the Dart
  compiler to complain about.
- Event names, property names and types are validated at parse time, so
  nothing that could break out of a string literal or a doc comment reaches
  the generator. Types are checked against a deliberately narrow subset of
  Dart type syntax, since the string is interpolated into a field declaration.
- `generateEventsLibrary` escapes `'`, `\`, `$` and newlines independently.
  It is public API, so it can be handed a schema that never went through the
  parser.

The category list is mirrored as strings in `parser.dart` because the package
deliberately has no dependency on `liquid_analytics` — it needs updating if
`ConsentCategory` gains a value.

Still open, deliberately: a property named after a Dart keyword (`class`,
`default`, …) generates code that will not compile. It is a typo that fails
loudly at build time rather than a correctness or safety problem.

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

P0, P1, P3 and P4 are done. What remains is **P2**, then P5.

P2 is the only thing standing between the library and a confident launch, and
the one item no amount of local work can close — it needs provider accounts
and a device. P5 is deliberately gated behind it, so the first wave of users
does not land on an unverified integration path.

## Deferred / not planned

- Splitting the inspector out of `liquid_analytics_ui`. It has no third-party
  dependency, so it costs consumers nothing to carry.
- Web and desktop as first-class targets. The core is platform-agnostic and
  pub.dev already reports support, but nothing has been verified there.
- A built-in consent persistence backend. Currently documented as a
  `ConsentPolicy.defaults` recipe; worth revisiting if users ask for it rather
  than pre-emptively adding a storage dependency.
- Chasing 160/160 on `liquid_posthog`, `liquid_mixpanel` and `liquid_segment`.
  They sit at 150 because `posthog_flutter`, `mixpanel_flutter` and
  `segment_analytics` are not wasm-ready, which costs 10 points in pana's
  "Platform support" section. This is inherited from the vendor SDKs and is
  **not fixable in liquid** — it resolves if and when those packages ship
  wasm-compatible releases. Do not re-investigate.
