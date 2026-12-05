import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

import 'fake_clarity_client.dart';

LiquidMessage _msg(
  LiquidMessageType type, {
  String? name,
  String? userId,
  Map<String, Object?> properties = const {},
  Map<String, Object?> traits = const {},
}) => LiquidMessage(
  type: type,
  name: name,
  userId: userId,
  properties: properties,
  traits: traits,
);

void main() {
  late FakeClarityClient client;
  late ClarityRecorder recorder;

  setUp(() {
    client = FakeClarityClient();
    recorder = fakeRecorder(client);
  });

  void startRecording() {
    recorder.applyConsent(replayGranted: true, adsGranted: false);
    client.calls.clear();
  }

  test('advertises no alias, and group only with a tag key', () {
    expect(
      ClaritySink(recorder: recorder).capabilities,
      isNot(contains(LiquidCapability.alias)),
    );
    expect(
      ClaritySink(recorder: recorder).capabilities,
      isNot(contains(LiquidCapability.group)),
    );
    expect(
      ClaritySink(
        recorder: recorder,
        mapper: const ClarityMessageMapper(groupTagKey: 'org'),
      ).capabilities,
      contains(LiquidCapability.group),
    );
  });

  group('while recording', () {
    late ClaritySink sink;

    setUp(() async {
      sink = ClaritySink(recorder: recorder);
      await sink.init();
      startRecording();
    });

    test('track sends only the event name', () async {
      await sink.deliver(
        _msg(
          LiquidMessageType.track,
          name: 'checkout',
          properties: {'card': '4111'},
        ),
      );
      expect(client.calls, ['event(checkout)']);
    });

    test('screen sends a sanitized name', () async {
      await sink.deliver(_msg(LiquidMessageType.screen, name: '/users/42'));
      expect(client.calls, ['screen(/users/:id)']);
    });

    test('identify sends no user id or traits by default', () async {
      await sink.deliver(
        _msg(
          LiquidMessageType.identify,
          userId: 'jane@example.com',
          traits: {'plan': 'pro'},
        ),
      );
      expect(client.calls, isEmpty);
    });

    test(
      'identify sends a hashed id and allowlisted traits when configured',
      () async {
        final configured = ClaritySink(
          recorder: recorder,
          mapper: const ClarityMessageMapper(
            userId: ClarityUserIdPolicy.hashed(salt: 's'),
            traitTags: {'plan'},
          ),
        );
        await configured.deliver(
          _msg(
            LiquidMessageType.identify,
            userId: 'jane@example.com',
            traits: {'plan': 'pro', 'email': 'jane@example.com'},
          ),
        );
        expect(client.calls, hasLength(2));
        expect(
          client.calls.first,
          matches(RegExp(r'^userId\([0-9a-f]{64}\)$')),
        );
        expect(client.calls.last, 'tag(plan=pro)');
        expect(client.calls.join(), isNot(contains('jane')));
      },
    );

    test('group sets the configured tag', () async {
      final configured = ClaritySink(
        recorder: recorder,
        mapper: const ClarityMessageMapper(groupTagKey: 'org'),
      );
      await configured.deliver(_msg(LiquidMessageType.group, name: 'acme'));
      expect(client.calls, ['tag(org=acme)']);
    });

    test('reset starts a new session', () async {
      await sink.deliver(_msg(LiquidMessageType.reset));
      expect(client.calls, ['newSession']);
    });
  });

  group('while not recording', () {
    test('nothing reaches Clarity', () async {
      final sink = ClaritySink(
        recorder: recorder,
        mapper: const ClarityMessageMapper(userId: ClarityUserIdPolicy.raw()),
      );
      await sink.init();

      await sink.deliver(_msg(LiquidMessageType.track, name: 'e'));
      await sink.deliver(_msg(LiquidMessageType.screen, name: 'home'));
      await sink.deliver(_msg(LiquidMessageType.identify, userId: 'u1'));
      await sink.deliver(_msg(LiquidMessageType.reset));

      expect(client.calls, isEmpty);
    });

    test(
      'the latest user and screen are applied when recording starts',
      () async {
        final sink = ClaritySink(
          recorder: recorder,
          mapper: const ClarityMessageMapper(
            userId: ClarityUserIdPolicy.raw(),
            traitTags: {'plan'},
          ),
        );
        await sink.init();
        await sink.deliver(
          _msg(
            LiquidMessageType.identify,
            userId: 'u1',
            traits: {'plan': 'pro'},
          ),
        );
        await sink.deliver(_msg(LiquidMessageType.screen, name: 'home'));
        await sink.deliver(_msg(LiquidMessageType.track, name: 'dropped'));

        recorder.applyConsent(replayGranted: true, adsGranted: false);

        expect(client.calls, [
          'consent(ads: false, analytics: true)',
          'userId(u1)',
          'tag(plan=pro)',
          'screen(home)',
        ]);
      },
    );

    test('a reset before recording forgets the user', () async {
      final sink = ClaritySink(
        recorder: recorder,
        mapper: const ClarityMessageMapper(userId: ClarityUserIdPolicy.raw()),
      );
      await sink.init();
      await sink.deliver(_msg(LiquidMessageType.identify, userId: 'u1'));
      await sink.deliver(_msg(LiquidMessageType.reset));

      recorder.applyConsent(replayGranted: true, adsGranted: false);
      expect(client.calls, isNot(contains('userId(u1)')));
    });

    test('a revoked recorder stops forwarding', () async {
      final sink = ClaritySink(recorder: recorder);
      await sink.init();
      startRecording();
      recorder.applyConsent(replayGranted: false, adsGranted: false);
      client.calls.clear();

      await sink.deliver(_msg(LiquidMessageType.track, name: 'e'));
      expect(client.calls, isEmpty);
    });
  });

  test('dispose stops listening to the recorder', () async {
    final sink = ClaritySink(
      recorder: recorder,
      mapper: const ClarityMessageMapper(userId: ClarityUserIdPolicy.raw()),
    );
    await sink.init();
    await sink.deliver(_msg(LiquidMessageType.identify, userId: 'u1'));
    await sink.dispose();

    recorder.applyConsent(replayGranted: true, adsGranted: false);
    expect(client.calls, isNot(contains('userId(u1)')));
  });
}
