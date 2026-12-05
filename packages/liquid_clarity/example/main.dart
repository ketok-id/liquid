// Microsoft Clarity session replay that starts only after a sessionReplay
// consent grant, with masking and a paused payment page.
import 'package:flutter/material.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final recorder = ClarityRecorder(
    config: ClarityConfig(projectId: 'your-project-id'),
  );

  final liquid = Liquid(
    sinks: [
      ClaritySink(
        recorder: recorder,
        mapper: const ClarityMessageMapper(
          userId: ClarityUserIdPolicy.hashed(salt: 'keep-this-secret'),
        ),
      ),
    ],
    consent: const ConsentPolicy(
      map: {
        ConsentCategory.analytics: ['clarity'],
      },
    ),
  );
  await liquid.init();

  runApp(
    LiquidClarity(
      recorder: recorder,
      consent: liquid.consent,
      child: MaterialApp(
        navigatorObservers: [
          LiquidNavigatorObserver(liquid),
          ClarityRouteObserver.names(
            recorder: recorder,
            routeNames: {'/payment'},
          ),
        ],
        routes: {
          '/': (context) => Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Masked in every recording.
                  const ClarityMask(child: Text('Jane Doe')),
                  FilledButton(
                    onPressed: () {
                      liquid.consent
                        ..grant(ConsentCategory.analytics)
                        ..grant(ConsentCategory.sessionReplay);
                    },
                    child: const Text('Allow session recording'),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed('/payment'),
                    child: const Text('Pay'),
                  ),
                ],
              ),
            ),
          ),
          // Recording pauses while this page is shown.
          '/payment': (_) => const Scaffold(body: Text('Card details')),
        },
      ),
    ),
  );
}
