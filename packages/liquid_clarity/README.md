# liquid_clarity

[Microsoft Clarity](https://clarity.microsoft.com/mobile-apps) session replay
and heatmaps for
[`liquid_analytics`](https://pub.dev/packages/liquid_analytics), recording only
after the user grants `ConsentCategory.sessionReplay`.

Android and iOS only, like Clarity's Flutter SDK. Requires Flutter 3.32 or
later.

## How it fits liquid

Clarity records the screen natively, outside liquid's message pipeline, so
liquid's consent gate cannot stop it on its own. This package has two parts:

- **`LiquidClarity` + `ClarityRecorder`** control the recorder itself:

  | `sessionReplay` consent | Clarity |
  |---|---|
  | not granted | never initialized; nothing is captured |
  | granted | initialized and recording |
  | revoked | `Clarity.pause()` and analytics storage consent withdrawn |
  | granted again | `Clarity.resume()` |

  Clarity cannot be shut down once started, so a revocation pauses it for the
  rest of the process. On the next launch, a denied category means Clarity is
  never initialized. `Clarity.consent(false, false)` alone does not stop
  recording (Clarity keeps capturing with a per-session id), which is why
  revocation also pauses.

- **`ClaritySink`** labels recordings with liquid's screens, events and user.
  It forwards nothing unless recording is active.

## Install

```yaml
dependencies:
  liquid_analytics: ^0.3.0
  liquid_clarity: ^0.1.0
```

## Use

```dart
final recorder = ClarityRecorder(
  config: ClarityConfig(projectId: 'your-project-id'),
);

final liquid = Liquid(
  sinks: [ClaritySink(recorder: recorder)],
  consent: const ConsentPolicy(
    map: {
      // Labels (screens, events) are analytics data; the recording itself is
      // gated separately on sessionReplay.
      ConsentCategory.analytics: ['clarity'],
    },
  ),
);
await liquid.init();

runApp(
  LiquidClarity(
    recorder: recorder,
    consent: liquid.consent,
    child: const MyApp(),
  ),
);
```

Place `LiquidClarity` at the root, above `MaterialApp`. Ask for consent with
its own toggle, for example:

```dart
showLiquidConsentSheet(
  context: context,
  controller: liquid.consent,
  categories: const [
    ConsentCategory.analytics,
    ConsentCategory.sessionReplay,
  ],
);
```

`ConsentController.grantAll()` includes `sessionReplay`, so an "Accept all"
button grants recording too. Make sure the banner says so.

## Message mapping

| liquid message | Clarity call |
|---|---|
| `track` | `sendCustomEvent(name)`. Properties are never sent. |
| `screen` | `setCurrentScreenName(name)`, sanitized (see below) |
| `identify` | `setCustomUserId` per `ClarityUserIdPolicy` (none by default), plus allowlisted traits as `setCustomTag` |
| `group` | `setCustomTag(groupTagKey, id)` when `groupTagKey` is set; otherwise not advertised |
| `reset` | `startNewSession`; the remembered user is forgotten |
| `alias` | not supported |

The latest user, tags and screen name are kept while recording is inactive
and applied as soon as it starts.

## Keeping personal data out of recordings

Clarity keeps recordings for 30 days (favorites and a sample for up to 9
months), and the only way to delete one user's data is to delete the whole
project. Clarity must not be used in apps aimed at users under 18. Use these
layers together:

1. **Dashboard masking mode.** Settings > Masking in the Clarity dashboard,
   applied to the whole app. *Strict* masks all text and images; *Balanced*
   (the default) masks inputs, numbers and email addresses; *Relaxed* masks
   inputs only. Text fields are masked in every mode. Use Strict for apps
   that show financial, health or identity data. Changes take up to an hour
   and are not applied to existing recordings.

2. **Mask widgets.** Flutter has no masking by id or class; wrap sensitive
   widgets instead. `ClarityUnmask` reveals content inside a masked parent.

   ```dart
   ClarityMask(child: Text(user.fullName));
   ClarityMask(child: CardNumberField());
   ```

   Wrap liquid's in-app inspector (`LiquidInspector` from
   `liquid_analytics_ui`) in `ClarityMask` too: it shows raw event payloads.

3. **Pause on sensitive pages.** Nothing at all is captured while paused:

   ```dart
   MaterialApp(
     navigatorObservers: [
       ClarityRouteObserver.names(
         recorder: recorder,
         routeNames: {'/checkout/payment', '/kyc'},
       ),
     ],
   );
   ```

   Only page routes change the decision, so a dialog over a paused page stays
   paused. Use the `shouldPause` constructor for custom matching.

4. **What the sink sends.**
   - **User id:** `ClarityUserIdPolicy.none()` (default) sends nothing.
     `.hashed(salt: ...)` sends a salted SHA-256, so a user's sessions can be
     grouped without revealing who they are. `.raw()` sends the id unchanged;
     use it only for ids that are already opaque.
   - **Traits:** only keys in `traitTags` become custom tags. Empty by default.
   - **Screen names:** query strings and fragments are dropped, and path
     segments that look like ids (digits, UUIDs, long hex, anything with `@`)
     become `:id`, so `/users/8812/orders?ref=mail` is sent as
     `/users/:id/orders`. Pass `screenNameSanitizer` to replace this.
   - **Event properties:** never sent.

   ```dart
   ClaritySink(
     recorder: recorder,
     mapper: const ClarityMessageMapper(
       userId: ClarityUserIdPolicy.hashed(salt: 'keep-this-secret'),
       traitTags: {'plan'},
     ),
   );
   ```

## Linking replays from other tools

`recorder.sessionUrl` is the current recording's URL, or `null` before one
starts.

## Testing

Every Clarity call goes through `ClarityClient`. Pass a fake that
`implements ClarityClient` to `ClarityRecorder(client: ...)`; see this
package's tests.
