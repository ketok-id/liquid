import 'package:flutter/foundation.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_analytics_ui/liquid_analytics_ui.dart';

/// Shared analytics stack for the example app.
///
/// Uses [RecordingSink] (inspector + DevTools), [DebugSink] (console), and
/// two [FakeSink]s so fan-out / consent mapping are visible without provider
/// API keys.
class AppLiquid {
  AppLiquid._();

  static final FakeSink analyticsLog = FakeSink(id: 'analytics_log');
  static final FakeSink marketingLog = FakeSink(id: 'marketing_log');
  static final RecordingSink recording =
      RecordingSink(postDevToolsEvents: true);
  static final DebugSink debug = DebugSink();

  static late final Liquid client;

  /// Builds and initializes the client. Call once from [main].
  static Future<void> init() async {
    client = Liquid(
      sinks: [
        recording,
        debug,
        analyticsLog,
        marketingLog,
      ],
      middleware: [
        GlobalContext({
          'app': 'liquid_example',
          'env': kReleaseMode ? 'prod' : 'dev',
        }),
        PiiRedactor(fields: {'email', 'phone'}),
      ],
      consent: const ConsentPolicy(
        requireOptIn: true,
        map: {
          ConsentCategory.analytics: ['analytics_log', 'recording', 'debug'],
          ConsentCategory.marketing: ['marketing_log', 'recording', 'debug'],
        },
      ),
      delivery: const DeliveryOptions(
        flushOnBackground: true,
      ),
    );
    await client.init();
  }

  static Future<void> dispose() => client.dispose();
}
