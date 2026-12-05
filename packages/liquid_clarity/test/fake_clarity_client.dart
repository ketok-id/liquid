import 'package:flutter/widgets.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

/// Records every Clarity call instead of reaching the SDK.
class FakeClarityClient implements ClarityClient {
  final List<String> calls = [];

  @override
  Widget wrap({required Widget child, required ClarityConfig config}) {
    calls.add('wrap');
    return FakeClarityRoot(child: child);
  }

  @override
  bool consent({required bool adsStorage, required bool analyticsStorage}) {
    calls.add('consent(ads: $adsStorage, analytics: $analyticsStorage)');
    return true;
  }

  @override
  bool pause() {
    calls.add('pause');
    return true;
  }

  @override
  bool resume() {
    calls.add('resume');
    return true;
  }

  @override
  bool setCustomUserId(String customUserId) {
    calls.add('userId($customUserId)');
    return true;
  }

  @override
  bool setCustomTag(String key, String value) {
    calls.add('tag($key=$value)');
    return true;
  }

  @override
  bool sendCustomEvent(String value) {
    calls.add('event($value)');
    return true;
  }

  @override
  bool setCurrentScreenName(String? screenName) {
    calls.add('screen($screenName)');
    return true;
  }

  @override
  bool startNewSession(void Function(String sessionId) onStarted) {
    calls.add('newSession');
    return true;
  }

  @override
  String? getCurrentSessionUrl() => 'https://clarity.example/session';
}

/// Stands in for Clarity's root widget.
class FakeClarityRoot extends StatelessWidget {
  const FakeClarityRoot({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

ClarityRecorder fakeRecorder(
  FakeClarityClient client, {
  ConsentCategory? adsCategory = ConsentCategory.marketing,
}) => ClarityRecorder(
  config: ClarityConfig(projectId: 'abc123'),
  client: client,
  adsCategory: adsCategory,
);
