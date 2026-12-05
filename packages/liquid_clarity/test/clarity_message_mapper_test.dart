import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_clarity/liquid_clarity.dart';

void main() {
  group('ClarityUserIdPolicy', () {
    test('none sends nothing, and is the default', () {
      expect(const ClarityUserIdPolicy.none().apply('u-1'), isNull);
      expect(const ClarityMessageMapper().customUserId('u-1'), isNull);
    });

    test('raw passes the id through', () {
      expect(const ClarityUserIdPolicy.raw().apply('u-1'), 'u-1');
    });

    test('hashed is a stable salted SHA-256 that hides the id', () {
      const policy = ClarityUserIdPolicy.hashed(salt: 'pepper');
      final hash = policy.apply('jane@example.com')!;

      expect(hash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(hash, isNot(contains('jane')));
      expect(policy.apply('jane@example.com'), hash);
      expect(
        const ClarityUserIdPolicy.hashed(
          salt: 'other',
        ).apply('jane@example.com'),
        isNot(hash),
      );
    });

    test('a blank id sends nothing', () {
      expect(const ClarityUserIdPolicy.raw().apply('  '), isNull);
    });
  });

  group('event names', () {
    const mapper = ClarityMessageMapper();

    test('are trimmed, and blank names are skipped', () {
      expect(mapper.eventName('  checkout '), 'checkout');
      expect(mapper.eventName('   '), isNull);
      expect(mapper.eventName(null), isNull);
    });

    test('are truncated to 254 characters', () {
      expect(mapper.eventName('x' * 300), hasLength(254));
    });
  });

  group('screen names', () {
    test('ids, query strings and emails are stripped by default', () {
      const mapper = ClarityMessageMapper();
      expect(
        mapper.screenName('/users/8812/orders?ref=mail#top'),
        '/users/:id/orders',
      );
      expect(
        mapper.screenName('/o/3f2b8c1e-9a7d-4c1e-8f00-1a2b3c4d5e6f'),
        '/o/:id',
      );
      expect(mapper.screenName('/t/a1b2c3d4e5f60718'), '/t/:id');
      expect(mapper.screenName('/invite/jane@example.com'), '/invite/:id');
      expect(mapper.screenName('Settings'), 'Settings');
    });

    test('a custom sanitizer replaces the default', () {
      final mapper = ClarityMessageMapper(
        screenNameSanitizer: (name) => name == 'secret' ? null : 'S:$name',
      );
      expect(mapper.screenName('home'), 'S:home');
      expect(mapper.screenName('secret'), isNull);
    });

    test('are truncated to 255 characters', () {
      expect(
        const ClarityMessageMapper().screenName('z' * 400),
        hasLength(255),
      );
    });
  });

  group('trait tags', () {
    test('nothing is forwarded without an allowlist', () {
      expect(
        const ClarityMessageMapper().tagsForTraits({'plan': 'pro'}),
        isEmpty,
      );
    });

    test('only allowlisted scalar, non-blank traits become tags', () {
      const mapper = ClarityMessageMapper(
        traitTags: {'plan', 'seats', 'beta', 'address', 'blank', 'missing'},
      );
      final tags = mapper.tagsForTraits({
        'plan': 'pro',
        'seats': 12,
        'beta': true,
        'email': 'jane@example.com',
        'address': {'city': 'Oslo'},
        'blank': ' ',
      });
      expect(tags, {'plan': 'pro', 'seats': '12', 'beta': 'true'});
    });

    test('values are truncated to 255 characters', () {
      const mapper = ClarityMessageMapper(traitTags: {'note'});
      expect(mapper.tagsForTraits({'note': 'n' * 300})['note'], hasLength(255));
    });
  });

  test('group ids need a tag key', () {
    expect(const ClarityMessageMapper().groupId('acme'), isNull);
    expect(
      const ClarityMessageMapper(groupTagKey: 'org').groupId(' acme '),
      'acme',
    );
  });
}
