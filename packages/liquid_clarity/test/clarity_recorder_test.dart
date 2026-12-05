import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

import 'fake_clarity_client.dart';

void main() {
  late FakeClarityClient client;
  late ClarityRecorder recorder;
  late ConsentController consent;

  setUp(() {
    client = FakeClarityClient();
    recorder = fakeRecorder(client);
    consent = ConsentController(const ConsentPolicy());
  });

  test('undecided replay never touches the SDK', () {
    recorder.syncWith(consent);

    expect(recorder.isStarted, isFalse);
    expect(recorder.isRecording, isFalse);
    expect(recorder.sessionUrl, isNull);
    expect(client.calls, isEmpty);
  });

  test('granting analytics alone does not start recording', () {
    consent.grant(ConsentCategory.analytics);
    recorder.syncWith(consent);

    expect(recorder.isStarted, isFalse);
    expect(client.calls, isEmpty);
  });

  test('a replay grant starts recording and notifies', () {
    var notified = 0;
    recorder.addListener(() => notified++);

    consent.grant(ConsentCategory.sessionReplay);
    recorder.syncWith(consent);

    expect(recorder.isStarted, isTrue);
    expect(recorder.isRecording, isTrue);
    expect(client.calls, ['consent(ads: false, analytics: true)']);
    expect(notified, 1);
  });

  test('ads storage follows the ads category', () {
    consent
      ..grant(ConsentCategory.sessionReplay)
      ..grant(ConsentCategory.marketing);
    recorder.syncWith(consent);
    expect(client.calls.last, 'consent(ads: true, analytics: true)');

    final noAds = FakeClarityClient();
    fakeRecorder(noAds, adsCategory: null).syncWith(consent);
    expect(noAds.calls.last, 'consent(ads: false, analytics: true)');
  });

  test('revoking pauses and withdraws consent; granting again resumes', () {
    consent.grant(ConsentCategory.sessionReplay);
    recorder.syncWith(consent);
    client.calls.clear();

    consent.deny(ConsentCategory.sessionReplay);
    recorder.syncWith(consent);
    expect(recorder.isActive, isFalse);
    expect(recorder.isStarted, isTrue, reason: 'Clarity cannot be shut down');
    expect(client.calls, ['pause', 'consent(ads: false, analytics: false)']);

    client.calls.clear();
    consent.grant(ConsentCategory.sessionReplay);
    recorder.syncWith(consent);
    expect(recorder.isRecording, isTrue);
    expect(client.calls, ['consent(ads: false, analytics: true)', 'resume']);
  });

  test('an opt-out policy records while undecided', () {
    recorder.syncWith(
      ConsentController(const ConsentPolicy(requireOptIn: false)),
    );
    expect(recorder.isRecording, isTrue);
  });

  group('pause reasons', () {
    test('a pause requested before start applies when recording starts', () {
      recorder.pauseFor(#payment);
      expect(client.calls, isEmpty);

      consent.grant(ConsentCategory.sessionReplay);
      recorder.syncWith(consent);
      expect(client.calls, contains('pause'));
      expect(recorder.isActive, isTrue);
      expect(recorder.isRecording, isFalse);

      recorder.resumeFor(#payment);
      expect(client.calls.last, 'resume');
      expect(recorder.isRecording, isTrue);
    });

    test('recording resumes only once every reason is lifted', () {
      consent.grant(ConsentCategory.sessionReplay);
      recorder
        ..syncWith(consent)
        ..pauseFor(#payment);
      consent.deny(ConsentCategory.sessionReplay);
      recorder.syncWith(consent);
      client.calls.clear();

      recorder.resumeFor(#payment);
      expect(client.calls, isEmpty, reason: 'consent still withdrawn');

      consent.grant(ConsentCategory.sessionReplay);
      recorder.syncWith(consent);
      expect(client.calls, contains('resume'));
      expect(recorder.isRecording, isTrue);
    });

    test('pause and resume are not repeated', () {
      consent.grant(ConsentCategory.sessionReplay);
      recorder
        ..syncWith(consent)
        ..pauseFor(#a)
        ..pauseFor(#b)
        ..resumeFor(#a);
      expect(client.calls.where((c) => c == 'pause'), hasLength(1));
      expect(client.calls, isNot(contains('resume')));
    });
  });
}
