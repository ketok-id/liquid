# Provider verification checklist

What the test suite **cannot** prove, and how to close it manually.

## What is already covered

Each adapter has sink tests that inject a fake vendor client declared with
`implements <VendorType>`. That gives two guarantees:

- **Signatures** are checked by the compiler against the real SDK. If a vendor
  changes a method shape, the build breaks rather than failing at runtime.
- **Mapping** is asserted: the right vendor method is called for each message
  type, with correctly sanitized, coerced and null-stripped arguments.

## What is not covered

Everything past the vendor SDK's Dart boundary:

- Whether the provider's **native layer or backend accepts** the payload.
- Whether events actually **appear in the dashboard**, under the expected
  event and property names.
- Whether `applyConsent` genuinely **stops collection** at the vendor.
- Platform-channel behaviour on a real iOS/Android device.

Closing that needs real projects and a device. It is a one-time pass per
provider, worth repeating on major SDK upgrades.

## Setup (example app)

`examples/liquid_example` wires optional real sinks from **compile-time
`--dart-define` values** so secrets never enter the tree. Fake sinks still run
so the demo works without keys.

```bash
# From repo root
flutter pub get
cd examples/liquid_example

# Prefer a real device — some SDKs differ on simulator
flutter devices

flutter run -d <device_id> \
  --dart-define=LIQUID_POSTHOG_API_KEY=phc_... \
  --dart-define=LIQUID_POSTHOG_HOST=https://us.i.posthog.com \
  --dart-define=LIQUID_MIXPANEL_TOKEN=... \
  --dart-define=LIQUID_AMPLITUDE_API_KEY=... \
  --dart-define=LIQUID_SEGMENT_WRITE_KEY=... \
  --dart-define=LIQUID_CLARITY_PROJECT_ID=...
```

Only the defines you set construct a sink. On launch the log line
`[liquid_example] real providers: …` lists them; the home **Pipeline snapshot**
card and Settings also show active ids.

In the app:

1. **Accept analytics** (banner or Settings) — otherwise events buffer.
2. Open **Settings → Provider verification** and tap each action.
3. Confirm in each provider dashboard (links below).
4. Use **Flush now** after bursts; background the app to exercise
   `flushOnBackground`. The example persists the offline queue under the app
   support directory (`JsonDeliveryStore`) for force-quit replay.

Remember `ConsentPolicy.map` is an allowlist — a sink id missing from it
receives nothing, which will look exactly like a broken integration. The
example already adds every constructed provider id to
`ConsentCategory.analytics`.

### Firebase (separate)

Firebase is not toggled via dart-define: it needs `firebase_core`,
`Firebase.initializeApp`, and platform files (`google-services.json` /
`GoogleService-Info.plist`). Use the package example as a template:

`packages/liquid_firebase/example/main.dart`

Wire `FirebaseSink()` into your own app (or extend the example once Firebase
is configured for the app id), then complete the Firebase column below.

## Per-provider checks

Work through each message type the adapter advertises. Skip rows marked "—";
those capabilities are deliberately not advertised and should produce **no**
call at all.

| Message | Firebase | PostHog | Mixpanel | Amplitude | Segment |
|---|---|---|---|---|---|
| `track` | ☐ | ☐ | ☐ | ☐ | ☐ |
| `screen` | ☐ | ☐ | ☐ | ☐ | ☐ |
| `identify` | ☐ | ☐ | ☐ | ☐ | ☐ |
| `group` | — | ☐ | ☐ | ☐ | ☐ |
| `alias` | — | ☐ | ☐ | — | ☐ |
| `reset` | ☐ | ☐ | ☐ | ☐ | ☐ |

Where to look:

- **Firebase** — DebugView (enable with `adb shell setprop debug.firebase.analytics.app <pkg>`,
  or the `-FIRDebugEnabled` launch argument on iOS). Events can take minutes in
  the standard console; DebugView is near-real-time.
- **PostHog** — Activity feed.
- **Mixpanel** — Events view, plus the Users and Groups tabs for profiles.
- **Amplitude** — User Look-Up / real-time stream.
- **Segment** — Source Debugger.

Settings buttons map to the risky cases:

| Button | Exercises |
|---|---|
| Track (sanitize case) | Event name `Checkout Started!` + nested map/list props |
| Screen | Mixpanel/Amplitude `Screen Viewed` + `screen_name` |
| Identify (long trait) | Trait key longer than Firebase's 24-char limit |
| Group | `groupId` with type/key `company` |
| Alias | After anonymous traffic; Mixpanel needs prior distinct id |
| Identify (Segment traits) | `email` / `name` / `phone` as Spec fields |
| Reset | Vendor reset / clear |

### Things most likely to be wrong

These are the specific behaviours the unit tests assert but cannot prove
end-to-end:

1. **Firebase name sanitization.** Emit `liquid.track('Checkout Started!')` and
   confirm it lands as `Checkout_Started_`. Confirm a nested map property is
   absent rather than causing the event to be rejected wholesale.
2. **Firebase user-property limits.** Emit a trait with a name longer than 24
   characters and confirm it is accepted, truncated.
3. **Screen mapping on Mixpanel/Amplitude.** Both send a `track` named
   `Screen Viewed` with a `screen_name` property, not a native screen event.
   Confirm that reads sensibly in the dashboard.
4. **Group semantics.** liquid has a single-id `group()`; Mixpanel, Amplitude
   and PostHog all use a (type, id) pair supplied by `groupKey` /
   `groupType` / `defaultGroupType`. Confirm the group appears under the
   intended type (`company` in the example).
5. **Mixpanel `alias`.** Requires an existing distinct id; the sink skips the
   call when there is none. Verify aliasing after an anonymous session
   actually merges the identities.
6. **Segment reserved trait keys.** `email`, `name` and friends are peeled onto
   typed Spec fields rather than left in `custom`. Confirm they show as
   first-class traits.

### Consent bridging

For the three providers that expose it, confirm the vendor itself stops
collecting — not merely that liquid stops sending:

- ☐ **Firebase** — `applyConsent(analyticsGranted: false)`, then confirm
  Consent Mode is reflected and no further events arrive.
- ☐ **Mixpanel** — `applyConsent(granted: false)` → `optOutTracking`.
- ☐ **Amplitude** — `applyConsent(granted: false)` → `setOptOut(true)`.

PostHog and Segment expose no such bridge; for those, liquid's gate is the only
enforcement. Verify that denying consent stops delivery, and consider not
constructing those sinks at all until consent is granted.

### Offline and lifecycle

- ☐ Enable airplane mode, emit events, restore connectivity, confirm they
  arrive after the retry backoff.
- ☐ Emit while offline, force-quit the app, relaunch, and confirm the queued
  events still deliver (example uses `JsonDeliveryStore` on device).
- ☐ Background the app and confirm `flushOnBackground` drains the queue.
- ☐ **Revoke consent while events are queued**, then flush, and confirm they
  are dropped rather than sent. This is the 0.1.1 / 0.2.2 headline guarantee.

### Clarity (session replay)

Run the example with `LIQUID_CLARITY_PROJECT_ID` on a real Android or iOS
device; Clarity does not run on desktop or web. Live sessions show in the
dashboard within minutes, complete recordings after 30 minutes to 2 hours.
Settings shows a **Clarity** card with the recorder state (`not started`,
`recording`, `paused`) and the current session URL.

- ☐ **No grant, no recording.** Accept analytics only, browse for a minute,
  and confirm the Clarity card says `not started` and no session appears.
- ☐ **Grant starts it.** Settings > Consent > Session recording > Grant. The
  card turns to `recording` with a session URL, and the shop and cart keep
  their state.
- ☐ **Labels.** The recording's pages follow liquid screen names, and
  `checkout_started` / `payment_submitted` appear as custom events. Event
  properties are not attached.
- ☐ **User id is hashed.** Identify user (`user_demo`) and confirm the custom
  user id is a 64-character hex string and that the `plan` tag is set. The
  email must not appear anywhere.
- ☐ **Masking.** The Ada Lovelace profile card in Settings, every text field,
  and the debug inspector panel are masked. The rest of the screen is not
  blanked by masking the full-screen inspector overlay.
- ☐ **Pause on payment.** Cart > Enter payment details. The card shows
  `paused` while the page is open and the recording has a gap for it; it
  resumes after Pay or back.
- ☐ **Revocation.** Deny session recording mid-session: the card shows
  `paused` and the recording stops there. Kill and relaunch with it still
  denied: the card says `not started` and no new session appears.
- ☐ **Reset.** Reset session starts a new Clarity session. Note whether the
  old custom user id or `plan` tag carries into it; Clarity's docs do not say.

## Recording the result

Note the SDK versions verified against, since these checks are only valid for
the versions tested:

| Provider | Plugin version | Verified | Notes |
|---|---|---|---|
| Firebase | `firebase_analytics ^12.4.5` | | |
| PostHog | `posthog_flutter ^5.33.0` | | |
| Mixpanel | `mixpanel_flutter ^2.12.0` | | |
| Amplitude | `amplitude_flutter ^4.6.1` | | |
| Segment | `segment_analytics ^1.1.11` | | |
| Clarity | `clarity_flutter ^1.10.1` | | |
