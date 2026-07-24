import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_firebase/liquid_firebase.dart';

enum _Plan { free, pro }

void main() {
  const mapper = FirebaseEventMapper();

  group('sanitizeName', () {
    test('replaces illegal characters with underscores', () {
      expect(mapper.sanitizeName('checkout started!'), 'checkout_started_');
      expect(mapper.sanitizeName('add-to-cart'), 'add_to_cart');
    });

    test('strips leading non-letters so the name starts with a letter', () {
      expect(mapper.sanitizeName('3d_view'), 'd_view');
      expect(mapper.sanitizeName('_private'), 'private');
    });

    test('falls back to "event" when nothing usable remains', () {
      expect(mapper.sanitizeName('123'), 'event');
      expect(mapper.sanitizeName('   '), 'event');
    });

    test('truncates to the max length', () {
      final long = 'a' * 60;
      expect(mapper.sanitizeName(long).length, 40);
    });
  });

  group('coerceValue', () {
    test('passes numbers and strings through', () {
      expect(mapper.coerceValue(42), 42);
      expect(mapper.coerceValue(3.14), 3.14);
      expect(mapper.coerceValue('hello'), 'hello');
    });

    test('encodes booleans as ints by default', () {
      expect(mapper.coerceValue(true), 1);
      expect(mapper.coerceValue(false), 0);
    });

    test('encodes booleans as strings when configured', () {
      const m = FirebaseEventMapper(boolsAsInts: false);
      expect(m.coerceValue(true), 'true');
    });

    test('encodes enums by name and DateTime as ISO string', () {
      expect(mapper.coerceValue(_Plan.free), 'free');
      expect(mapper.coerceValue(_Plan.pro), 'pro');
      final dt = DateTime.utc(2026, 7, 24, 12);
      expect(mapper.coerceValue(dt), '2026-07-24T12:00:00.000Z');
    });

    test('drops unsupported nested structures', () {
      expect(mapper.coerceValue([1, 2, 3]), isNull);
      expect(mapper.coerceValue({'a': 1}), isNull);
    });

    test('truncates long string values', () {
      final long = 'x' * 150;
      expect((mapper.coerceValue(long)! as String).length, 100);
    });
  });

  group('sanitizeParameters', () {
    test('sanitizes names, coerces values, and drops nulls/unsupported', () {
      final result = mapper.sanitizeParameters({
        'cart value': 42.0,
        'is gift': true,
        'note': null,
        'tags': ['a', 'b'], // unsupported -> dropped
      });
      expect(result, {'cart_value': 42.0, 'is_gift': 1});
    });

    test('caps the number of parameters at the limit', () {
      final many = {for (var i = 0; i < 40; i++) 'p$i': i};
      expect(mapper.sanitizeParameters(many).length, 25);
    });
  });

  group('user properties', () {
    test('name uses the shorter 24-char limit', () {
      final long = 'u' * 40;
      expect(mapper.sanitizeUserPropertyName(long).length, 24);
    });

    test('value is coerced to a truncated string', () {
      expect(mapper.userPropertyValue(_Plan.pro), 'pro');
      expect(mapper.userPropertyValue(true), '1');
      expect(mapper.userPropertyValue('x' * 50)!.length, 36);
      expect(mapper.userPropertyValue(null), isNull);
    });
  });
}
