# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`liquid` — vendor-neutral analytics for Flutter. One typed event fans out to
every configured provider through a middleware pipeline and a GDPR-style
consent gate. Nine published packages plus a demo app, in a **Dart pub
workspace** driven by **melos**. All packages are published to pub.dev under
the `ketok.id` publisher.

## Commands

```bash
flutter pub get                 # ONE resolve at the root covers every member package
dart run melos run ci           # format-check + analyze + test — run before pushing
dart run melos run analyze      # flutter analyze in every package
dart run melos run test         # flutter test where a test/ dir exists
dart run melos run format       # dart format in place across the repo
```

Melos is a root dev dependency, so `dart run melos` works without a global
install. The nested `ci` script re-invokes a bare `melos` binary, so that path
additionally needs `dart pub global activate melos 7.8.2` with
`~/.pub-cache/bin` on PATH (CI does this explicitly).

A script carrying `packageFilters` (currently `test`) prompts for a package to
run when stdout is not a TTY, then crashes on `StdinException`. Redirecting or
piping its output therefore needs `dart run melos run test --no-select`. The
multi-step `ci` script is unaffected.

Single package / single test — run from inside the package, not the root:

```bash
cd packages/liquid_analytics && flutter test
cd packages/liquid_analytics && flutter test test/delivery_engine_test.dart
cd packages/liquid_analytics && flutter test test/liquid_test.dart --plain-name 'buffered events replay'
```

Demo app and codegen CLI:

```bash
cd examples/liquid_example && flutter run          # fake sinks, no API keys needed
dart run liquid_codegen:generate -i events.yaml -o lib/events.g.dart
```

Use **Flutter 3.41.9** — both workflows pin it.

## Architecture

Everything the app emits becomes a `LiquidMessage` (the normalized envelope,
`model/liquid_message.dart`) and flows through one path in `src/liquid.dart`:

```
track/log/screen/identify/group/alias  →  _serialize (ordering chain)
  →  middleware pipeline (in order, any may return null to drop)
  →  consent gate        (granted → deliver | denied → drop | unknown → buffer)
  →  DeliveryEngine      (capability + consent filter, queue, retry, batch)
  →  LiquidSink.deliver  (per provider package)
```

Load-bearing details, each of which exists to fix a specific bug — check the
corresponding test before changing them:

- **`Liquid._serialize`** chains every message onto `_chain`. `LiquidMiddleware.apply`
  returns `FutureOr`, so without the chain an async middleware lets a later
  event overtake an earlier one. The chain deliberately swallows errors so one
  bad message cannot poison the rest. Consequence: the pipeline is sequential,
  and a slow sink delays everything behind it — that is what `batchMode` is for.
- **Consent is re-checked at drain time** (`DeliveryEngine._drainQueue`), not
  just at enqueue. The queue is persistable and outlives the decision that
  admitted an entry, so a revocation in a later launch must still drop it. This
  is the library's headline guarantee.
- **`_drainQueue` works from a snapshot** and re-attaches entries that arrived
  mid-drain. Rebuilding the queue from the snapshot alone silently dropped
  anything enqueued while awaiting a slow sink.
- **`flush()` is re-entrant.** A call arriving mid-flush does not no-op; it
  schedules one shared follow-up pass.
- **Flush policies push, they are not polled.** `FlushPolicy.shouldFlush` is a
  notifying setter that wakes the engine via `onFlushRequested`.
- **`DeliveryEngine.start()` prepends** stored entries rather than replacing the
  queue — the `init()` assert is stripped in release, so events can already be
  queued when `start()` runs.
- **Queue persistence is debounced** (`DeliveryOptions.persistDebounce`, 200 ms;
  `Duration.zero` = write-through), because `DeliveryStore.save` replaces the
  whole queue. Always forced on flush and dispose.
- **`ConsentPolicy.map` is an explicit allowlist** once non-empty: a category
  with no entry reaches **no** sink (fails closed, warns once in debug). An
  entirely empty map disables category routing so every capable sink gets
  everything. A missing entry looks exactly like a broken integration —
  suspect this first when a sink receives nothing.
- **`ConsentCategory.necessary`** is always granted and bypasses the map;
  `Liquid.reset()` is emitted under it.
- **`ConsentCategory.sessionReplay`** is its own opt-in, separate from
  `analytics`. The gate only governs messages, so a replay integration must
  watch `statusOf(sessionReplay)` itself and never record before a grant.
  The codegen CLI mirrors the category names as strings in `parser.dart`
  (`_knownCategories`) and must be kept in sync with the enum.
- A sink only receives a message if it advertises the matching
  `LiquidCapability` (`LiquidMessage.capability`).

## Package layout

`packages/liquid_analytics` is the core and depends on **no** provider SDK.
Everything else depends on it, never on each other:

| Package | Role |
|---|---|
| `liquid_analytics` | Client, message model, consent, middleware, delivery engine, sink interface, `FakeSink`/`DebugSink`, navigator observer |
| `liquid_firebase` `liquid_posthog` `liquid_mixpanel` `liquid_amplitude` `liquid_segment` | One provider adapter each |
| `liquid_clarity` | Microsoft Clarity session replay: `ClarityRecorder` + `LiquidClarity` gate the native recorder on `sessionReplay`, `ClaritySink` labels recordings |
| `liquid_analytics_ui` | Consent banner/sheet, `RecordingSink`, in-app inspector (no third-party deps) |
| `liquid_go_router` | GoRouter observer — split out so the UI kit stays go_router-free |
| `liquid_codegen` | Pure-Dart YAML → typed `LiquidEvent` CLI, no core dependency |
| `examples/liquid_example` | Demo; fake sinks so it runs without API keys |

Adding a package means an entry in the root `pubspec.yaml` `workspace:` list
(melos derives its package list from it) plus `resolution: workspace` in the
package's own pubspec.

## Adapter conventions

Follow `liquid_firebase` as the reference:

1. **Pure mapper + thin sink.** All provider constraints (name sanitization,
   value coercion, null stripping, reserved keys) live in a separate, unit-
   tested mapper class; the sink just switches on `LiquidMessageType` and calls
   the vendor SDK.
2. **Declare `capabilities` honestly.** Firebase has no group/alias, so it does
   not advertise them and those messages never arrive. Don't advertise a
   capability you handle with an empty branch.
3. **Inject the vendor client** via an optional constructor arg falling back to
   the SDK singleton — this is what makes the sink testable.
4. **Test with a fake vendor client declared `implements <VendorType>`** (see
   `packages/liquid_mixpanel/test/mixpanel_sink_test.dart`), with
   `noSuchMethod` for the rest. The compiler then verifies every override
   against the real SDK signature, so a vendor API change breaks the build
   rather than failing at runtime. No live project or device required.
5. **Bridge consent to the vendor** with an `applyConsent(...)` method where the
   SDK supports it (Firebase Consent Mode, Mixpanel `optOutTracking`, Amplitude
   `setOptOut`). PostHog and Segment expose no such hook — liquid's gate is the
   only enforcement there.
6. **Package README carries a message → vendor call mapping table**, and the
   root README package table gets a row.

## Conventions and gotchas

- **Lints are strict**: `strict-casts`, `strict-raw-types`, `prefer_final_locals`
  and `public_member_api_docs` everywhere. Every public member needs a doc
  comment or analyze fails. `liquid_codegen` uses `package:lints/recommended`
  (pure Dart); everything else uses `flutter_lints`.
- **No emoji** in docs, UI copy, or code.
- **Commit messages are short and imperative**; per `CONTRIBUTING.md`, do not
  add co-author trailers.
- **Melos scripts must use the `run:` + `exec:` map form.** Written as a sibling
  of a string `exec:`, melos discards `concurrency` and falls back to one job
  per CPU, which races the Flutter tool's startup lock in CI.
- **Packages version independently** (core is ahead of the adapters). Bumping
  the core means updating dependent packages' `liquid_analytics` constraint.
- **`score.yml` runs pana with a per-package points-lost threshold.** It
  resolves from pub.dev, not the workspace, so a package requiring an
  unpublished sibling version fails there during a release — expected, not a
  regression. `liquid_posthog`, `liquid_mixpanel` and `liquid_segment` are
  allowed 10 lost points because their vendor SDKs aren't wasm-ready; that is
  not fixable here, don't re-investigate.

## Where to look

- `docs/ROADMAP.md` — current priorities (P2 real-provider verification is the
  live one), the known-good baseline to treat regressions against, and an
  explicit "deferred / not planned" list.
- `docs/PROVIDER_VERIFICATION.md` — what the test suite cannot prove, and the
  manual per-provider checklist to close it.
- `CONTRIBUTING.md` — setup and the new-adapter checklist.
