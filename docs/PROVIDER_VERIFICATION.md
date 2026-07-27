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

## Setup

Add real credentials to `examples/liquid_example` and swap the fake sinks in
`lib/analytics/app_liquid.dart` for the real ones:

```dart
sinks: [
  recording,                                  // keep: drives the inspector
  FirebaseSink(),                             // needs Firebase.initializeApp
  PostHogSink(apiKey: 'phc_...'),
  MixpanelSink(token: '...'),
  AmplitudeSink(apiKey: '...'),
  SegmentSink(writeKey: '...'),
],
consent: const ConsentPolicy(
  requireOptIn: true,
  map: {
    ConsentCategory.analytics: [
      'firebase', 'posthog', 'mixpanel', 'amplitude', 'segment',
    ],
  },
),
```

Remember `ConsentPolicy.map` is now an allowlist — a sink id missing from it
receives nothing, which will look exactly like a broken integration.

Run on a real device (not just a simulator — some SDKs behave differently):

```
cd examples/liquid_example && flutter run
```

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
   intended type.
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
- ☐ With a `JsonDeliveryStore` configured, emit while offline, force-quit the
  app, relaunch, and confirm the queued events still deliver.
- ☐ Background the app and confirm `flushOnBackground` drains the queue.
- ☐ **Revoke consent while events are queued**, then flush, and confirm they
  are dropped rather than sent. This is the 0.1.1 fix; it is worth verifying
  against a real backend since it is the library's headline guarantee.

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
