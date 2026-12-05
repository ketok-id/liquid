import 'package:flutter/foundation.dart';
import 'package:liquid_amplitude/liquid_amplitude.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';
import 'package:liquid_clarity/liquid_clarity.dart';
import 'package:liquid_mixpanel/liquid_mixpanel.dart';
import 'package:liquid_posthog/liquid_posthog.dart';
import 'package:liquid_segment/liquid_segment.dart';

import 'provider_config.dart';
import 'queue_store_io.dart' if (dart.library.html) 'queue_store_stub.dart';

/// Shared analytics stack for the example app.
///
/// Default demo: [RecordingSink], [DebugSink], and two [FakeSink]s so fan-out
/// and consent mapping are visible without provider API keys.
///
/// Provider verification (P2): pass API keys via `--dart-define` (see
/// [ProviderConfig]). Matching sinks are added to the pipeline and to the
/// analytics consent allowlist. Offline queue uses a JSON file under the
/// app support directory so force-quit replay can be exercised on device.
class AppLiquid {
  AppLiquid._();

  /// Fake sink mapped to the analytics category.
  static final FakeSink analyticsLog = FakeSink(id: 'analytics_log');

  /// Fake sink mapped to the marketing category.
  static final FakeSink marketingLog = FakeSink(id: 'marketing_log');

  /// Inspector + DevTools sink.
  static final RecordingSink recording =
      RecordingSink(postDevToolsEvents: true);

  /// Console sink (silent in release unless [DebugSink.enabled] is set).
  static final DebugSink debug = DebugSink();

  /// Live client after [init].
  static late final Liquid client;

  /// Ids of real provider sinks that were constructed in [init].
  static List<String> activeProviderIds = const [];

  /// Microsoft Clarity's recorder, or `null` without
  /// `LIQUID_CLARITY_PROJECT_ID`. Recording starts only once session
  /// recording consent is granted; see `LiquidClarity` in `main.dart`.
  static ClarityRecorder? clarity;

  /// Builds and initializes the client. Call once from [main].
  static Future<void> init() async {
    final realSinks = _buildRealSinks();
    activeProviderIds = realSinks.map((s) => s.id).toList(growable: false);

    final analyticsSinkIds = <String>[
      'analytics_log',
      'recording',
      'debug',
      ...activeProviderIds,
    ];

    if (activeProviderIds.isNotEmpty) {
      debugPrint(
        '[liquid_example] real providers: ${activeProviderIds.join(', ')}',
      );
    } else {
      debugPrint(
        '[liquid_example] no LIQUID_* dart-defines — fake sinks only. '
        'See docs/PROVIDER_VERIFICATION.md',
      );
    }

    final store = await createQueueStore();

    client = Liquid(
      sinks: [
        recording,
        debug,
        analyticsLog,
        marketingLog,
        ...realSinks,
      ],
      middleware: [
        GlobalContext({
          'app': 'liquid_example',
          'env': kReleaseMode ? 'prod' : 'dev',
          if (activeProviderIds.isNotEmpty)
            'providers': activeProviderIds.join(','),
        }),
        PiiRedactor(fields: {'email', 'phone'}),
      ],
      consent: ConsentPolicy(
        requireOptIn: true,
        map: {
          ConsentCategory.analytics: analyticsSinkIds,
          ConsentCategory.marketing: const [
            'marketing_log',
            'recording',
            'debug',
          ],
        },
      ),
      delivery: DeliveryOptions(
        flushOnBackground: true,
        store: store,
      ),
    );
    await client.init();
  }

  static List<LiquidSink> _buildRealSinks() {
    final sinks = <LiquidSink>[];

    if (ProviderConfig.posthogApiKey.isNotEmpty) {
      sinks.add(
        PostHogSink(
          apiKey: ProviderConfig.posthogApiKey,
          host: ProviderConfig.posthogHost,
          configure: (config) {
            config.debug = !kReleaseMode;
            config.captureApplicationLifecycleEvents = false;
          },
          defaultGroupType: 'company',
        ),
      );
    }

    if (ProviderConfig.mixpanelToken.isNotEmpty) {
      sinks.add(
        MixpanelSink(
          token: ProviderConfig.mixpanelToken,
          trackAutomaticEvents: false,
          groupKey: 'company',
        ),
      );
    }

    if (ProviderConfig.amplitudeApiKey.isNotEmpty) {
      sinks.add(
        AmplitudeSink(
          apiKey: ProviderConfig.amplitudeApiKey,
          groupType: 'company',
        ),
      );
    }

    if (ProviderConfig.clarityProjectId.isNotEmpty) {
      final recorder = ClarityRecorder(
        config: ClarityConfig(
          projectId: ProviderConfig.clarityProjectId,
          logLevel: kReleaseMode ? LogLevel.None : LogLevel.Info,
        ),
      );
      clarity = recorder;
      sinks.add(
        ClaritySink(
          recorder: recorder,
          mapper: const ClarityMessageMapper(
            // A demo salt. A real app keeps its salt out of source control.
            userId: ClarityUserIdPolicy.hashed(salt: 'liquid-example'),
            traitTags: {'plan'},
          ),
        ),
      );
    }

    if (ProviderConfig.segmentWriteKey.isNotEmpty) {
      sinks.add(
        SegmentSink(
          writeKey: ProviderConfig.segmentWriteKey,
          debug: !kReleaseMode,
          trackApplicationLifecycleEvents: false,
        ),
      );
    }

    return sinks;
  }

  /// Tears down the client.
  static Future<void> dispose() => client.dispose();
}
