import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_segment/liquid_segment.dart';

enum _Plan { free, pro }

void main() {
  const mapper = SegmentPropertyMapper();

  group('convertValue', () {
    test('passes numbers, booleans and strings through unchanged', () {
      expect(mapper.convertValue(42), 42);
      expect(mapper.convertValue(3.14), 3.14);
      expect(mapper.convertValue(true), true);
      expect(mapper.convertValue('hi'), 'hi');
    });

    test('converts enums by name and DateTime to ISO-8601', () {
      expect(mapper.convertValue(_Plan.pro), 'pro');
      expect(
        mapper.convertValue(DateTime.utc(2026, 7, 24, 12)),
        '2026-07-24T12:00:00.000Z',
      );
    });

    test('converts nested maps recursively and drops null leaves', () {
      final result = mapper.convertValue({
        'tier': _Plan.free,
        'nested': {'when': DateTime.utc(2026), 'skip': null},
      });
      expect(result, {
        'tier': 'free',
        'nested': {'when': '2026-01-01T00:00:00.000Z'},
      });
    });

    test('converts lists recursively and drops null elements', () {
      expect(mapper.convertValue([1, _Plan.pro, null, 'x']), [1, 'pro', 'x']);
    });
  });

  group('mapProperties', () {
    test('drops null values so the result is a Map<String, dynamic>', () {
      final result = mapper.mapProperties({
        'a': 1,
        'b': null,
        'c': true,
      });
      expect(result, {'a': 1, 'c': true});
      expect(result, isA<Map<String, dynamic>>());
    });
  });

  group('mapUserTraits', () {
    test('returns null for an empty map', () {
      expect(mapper.mapUserTraits({}), isNull);
      expect(mapper.mapUserTraits({'x': null}), isNull);
    });

    test('peels reserved Spec keys onto typed fields', () {
      final traits = mapper.mapUserTraits({
        'email': 'a@b.co',
        'name': 'Ada',
        'age': 36,
        'plan': 'pro',
        'tier': _Plan.pro,
      })!;
      expect(traits.email, 'a@b.co');
      expect(traits.name, 'Ada');
      expect(traits.age, 36);
      expect(traits.custom['plan'], 'pro');
      expect(traits.custom['tier'], 'pro');
      expect(traits.custom.containsKey('email'), isFalse);
    });
  });

  group('mapGroupTraits', () {
    test('peels reserved Spec keys onto typed fields', () {
      final traits = mapper.mapGroupTraits({
        'name': 'Acme',
        'plan': 'enterprise',
        'region': 'eu',
      })!;
      expect(traits.name, 'Acme');
      expect(traits.plan, 'enterprise');
      expect(traits.custom['region'], 'eu');
      expect(traits.custom.containsKey('name'), isFalse);
    });
  });
}
