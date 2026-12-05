/// Compile-time credentials for optional real-provider sinks.
///
/// Pass keys with `--dart-define` so nothing secret lands in the tree:
///
/// ```bash
/// flutter run -d <device> \
///   --dart-define=LIQUID_POSTHOG_API_KEY=phc_... \
///   --dart-define=LIQUID_POSTHOG_HOST=https://us.i.posthog.com \
///   --dart-define=LIQUID_MIXPANEL_TOKEN=... \
///   --dart-define=LIQUID_AMPLITUDE_API_KEY=... \
///   --dart-define=LIQUID_SEGMENT_WRITE_KEY=... \
///   --dart-define=LIQUID_CLARITY_PROJECT_ID=...
/// ```
///
/// Empty values mean "do not construct that sink". The demo still runs with
/// fake sinks alone. Firebase is not wired here — it needs
/// `Firebase.initializeApp` plus platform config files; see
/// `docs/PROVIDER_VERIFICATION.md`.
class ProviderConfig {
  ProviderConfig._();

  /// PostHog project API key (`phc_...`).
  static const posthogApiKey = String.fromEnvironment('LIQUID_POSTHOG_API_KEY');

  /// PostHog host, e.g. `https://us.i.posthog.com` or `https://eu.i.posthog.com`.
  static const posthogHost = String.fromEnvironment(
    'LIQUID_POSTHOG_HOST',
    defaultValue: 'https://us.i.posthog.com',
  );

  /// Mixpanel project token.
  static const mixpanelToken = String.fromEnvironment('LIQUID_MIXPANEL_TOKEN');

  /// Amplitude project API key.
  static const amplitudeApiKey =
      String.fromEnvironment('LIQUID_AMPLITUDE_API_KEY');

  /// Segment source write key.
  static const segmentWriteKey =
      String.fromEnvironment('LIQUID_SEGMENT_WRITE_KEY');

  /// Microsoft Clarity project id (Clarity dashboard, Settings > Setup).
  /// Recording still waits for a session recording consent grant.
  static const clarityProjectId =
      String.fromEnvironment('LIQUID_CLARITY_PROJECT_ID');

  /// Whether any real provider key is set.
  static bool get hasAnyRealProvider =>
      posthogApiKey.isNotEmpty ||
      mixpanelToken.isNotEmpty ||
      amplitudeApiKey.isNotEmpty ||
      segmentWriteKey.isNotEmpty ||
      clarityProjectId.isNotEmpty;

  /// Human-readable list of providers that will be constructed.
  static List<String> get enabledProviderIds {
    final ids = <String>[];
    if (posthogApiKey.isNotEmpty) ids.add('posthog');
    if (mixpanelToken.isNotEmpty) ids.add('mixpanel');
    if (amplitudeApiKey.isNotEmpty) ids.add('amplitude');
    if (segmentWriteKey.isNotEmpty) ids.add('segment');
    if (clarityProjectId.isNotEmpty) ids.add('clarity');
    return ids;
  }
}
