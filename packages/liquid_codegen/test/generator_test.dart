import 'package:liquid_codegen/liquid_codegen.dart';
import 'package:test/test.dart';

void main() {
  test('parses YAML and generates LiquidEvent subclasses', () {
    const yaml = '''
doc: App analytics events.
events:
  checkout_started:
    category: analytics
    properties:
      cart_value: double
      is_gift: bool?
  marketing_ping:
    category: marketing
    properties:
      campaign: String
''';
    final schema = parseEventSchema(yaml);
    expect(schema.events, hasLength(2));
    expect(schema.events.first.className, 'CheckoutStarted');
    expect(schema.events.first.properties.map((p) => p.fieldName),
        ['cartValue', 'isGift']);

    final code = generateEventsLibrary(schema);
    expect(code, contains('class CheckoutStarted extends LiquidEvent'));
    expect(code, contains("String get name => 'checkout_started'"));
    expect(code, contains('required this.cartValue'));
    expect(code, contains('this.isGift'));
    expect(code, contains("'cart_value': cartValue"));
    expect(code, contains("if (isGift != null) 'is_gift': isGift"));
    expect(code, contains('class MarketingPing extends LiquidEvent'));
    expect(
      code,
      contains('ConsentCategory get category => ConsentCategory.marketing'),
    );
  });

  test('sessionReplay is a known category', () {
    const yaml = '''
events:
  replay_bookmarked:
    category: sessionReplay
''';
    final code = generateEventsLibrary(parseEventSchema(yaml));
    expect(
      code,
      contains('ConsentCategory get category => ConsentCategory.sessionReplay'),
    );
  });

  test('event with no properties', () {
    const yaml = '''
events:
  app_opened:
''';
    final code = generateEventsLibrary(parseEventSchema(yaml));
    expect(code, contains('const AppOpened();'));
    expect(code, isNot(contains('Map<String, Object?> get properties')));
  });

  group('the schema is validated instead of reaching the generator', () {
    // Previously these were interpolated into the output untouched, so a typo
    // produced a Dart file that would not compile — and a hostile name could
    // write expressions into it.

    test('an unknown category is rejected by name', () {
      const yaml = '''
events:
  checkout_started:
    category: analitycs
''';
      expect(
        () => parseEventSchema(yaml),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('analitycs'), contains('analytics')),
          ),
        ),
      );
    });

    test('a name that could break out of a string literal is rejected', () {
      const yaml = r'''
events:
  "bad'); print('pwned": {}
''';
      expect(() => parseEventSchema(yaml), throwsFormatException);
    });

    test('a type that is not a Dart type is rejected', () {
      const yaml = '''
events:
  checkout_started:
    properties:
      cart_value: "int; final x = leak()"
''';
      expect(() => parseEventSchema(yaml), throwsFormatException);
    });

    test('ordinary generic types still parse', () {
      const yaml = '''
events:
  cart_viewed:
    properties:
      items: List<String>
      meta: Map<String, Object?>?
''';
      final code = generateEventsLibrary(parseEventSchema(yaml));
      expect(code, contains('final List<String> items;'));
      expect(code, contains('final Map<String, Object?>? meta;'));
    });
  });

  group('the generator escapes what it emits', () {
    // generateEventsLibrary is public API, so it can be handed a schema that
    // never went through parseEventSchema.

    test(r"a quote or $ in a name is escaped, not injected", () {
      const schema = EventSchema(
        events: [
          EventDefinition(
            name: r"it's $notAnExpression",
            properties: [
              EventProperty(name: 'ok', type: 'String', required: true),
            ],
          ),
        ],
      );

      final code = generateEventsLibrary(schema);
      expect(code, contains(r"String get name => 'it\'s \$notAnExpression';"));
      expect(code, isNot(contains(r"'it's")));
    });

    test('a newline in a name cannot escape the doc comment', () {
      const schema = EventSchema(
        events: [EventDefinition(name: 'first\nsecond', properties: [])],
      );

      final code = generateEventsLibrary(schema);
      for (final line in code.split('\n')) {
        if (line.contains('second')) {
          expect(
            line.trimLeft(),
            anyOf(startsWith('///'), startsWith('String get name')),
            reason: 'the second line must stay inside the comment or literal',
          );
        }
      }
    });
  });

  group('property defaults', () {
    String generate(String yaml) =>
        generateEventsLibrary(parseEventSchema(yaml));

    Matcher rejects(List<String> fragments) => throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf([for (final f in fragments) contains(f)]),
          ),
        );

    test('a default replaces null instead of dropping the key', () {
      final code = generate('''
events:
  login_success:
    properties:
      email:
        type: String?
        default: '-'
      cmd_id: String
''');
      expect(code, contains('this.email,'));
      expect(code, contains('final String? email;'));
      expect(code, contains("'email': email ?? '-',"));
      expect(code, isNot(contains('if (email != null)')));
      expect(code, contains("'cmd_id': cmdId,"));
    });

    test('the shorthand form generates the same code as the map form', () {
      final mapForm = generate('''
events:
  bid_placed:
    properties:
      email:
        type: String?
        default: '-'
      price:
        type: int?
        default: 0
''');
      final shorthand = generate('''
events:
  bid_placed:
    properties:
      email: String? = '-'
      price: int? = 0
''');
      expect(shorthand, mapForm);
    });

    test('each supported type is emitted as a Dart literal', () {
      final code = generate('''
events:
  bid_placed:
    properties:
      label: String? = "none"
      price: int? = 0
      ratio: double? = 0
      score: num? = 1.5
      is_auto: bool? = false
''');
      expect(code, contains("'label': label ?? 'none',"));
      expect(code, contains("'price': price ?? 0,"));
      expect(code, contains("'ratio': ratio ?? 0.0,"));
      expect(code, contains("'score': score ?? 1.5,"));
      expect(code, contains("'is_auto': isAuto ?? false,"));
    });

    test('a nullable property without a default is still dropped', () {
      final code = generate('''
events:
  bid_placed:
    properties:
      note: String?
''');
      expect(code, contains("if (note != null) 'note': note,"));
    });

    test(r'a quote or $ in a String default is escaped', () {
      final code = generate(r'''
events:
  bid_placed:
    properties:
      note:
        type: String?
        default: "it's $x"
''');
      expect(code, contains(r"'note': note ?? 'it\'s \$x',"));
    });

    test('a default must match the declared type', () {
      expect(
        () => parseEventSchema('''
events:
  bid_placed:
    properties:
      price: int? = '0'
'''),
        rejects(['price', 'bid_placed', 'int']),
      );
      expect(
        () => parseEventSchema('''
events:
  bid_placed:
    properties:
      ratio: double? = .nan
'''),
        rejects(['ratio', 'double']),
      );
    });

    test('an unquoted dash for a String default is rejected with a hint', () {
      expect(
        () => parseEventSchema('''
events:
  bid_placed:
    properties:
      email: String? = -
'''),
        rejects(['email', 'Quote it']),
      );
    });

    test('a default needs a nullable type', () {
      expect(
        () => parseEventSchema('''
events:
  bid_placed:
    properties:
      price: int = 0
'''),
        rejects(['price', 'non-nullable', 'int?']),
      );
    });

    test('a default on an unsupported type is rejected', () {
      expect(
        () => parseEventSchema('''
events:
  bid_placed:
    properties:
      tags:
        type: List<String>?
        default: []
'''),
        rejects(['tags', 'List<String>', 'String, int, double, num, bool']),
      );
    });

    test('an explicit null default and unknown keys are rejected', () {
      expect(
        () => parseEventSchema('''
events:
  bid_placed:
    properties:
      email:
        type: String?
        default: null
'''),
        rejects(['email', 'not a valid String']),
      );
      expect(
        () => parseEventSchema('''
events:
  bid_placed:
    properties:
      email:
        type: String?
        fallback: '-'
'''),
        rejects(['email', 'fallback']),
      );
    });

    test('a hand-built schema cannot inject a default through toString', () {
      final schema = EventSchema(
        events: [
          EventDefinition(
            name: 'bid_placed',
            properties: [
              EventProperty(
                name: 'note',
                type: 'Object',
                required: false,
                defaultValue: Uri.parse('x'),
              ),
            ],
          ),
        ],
      );
      expect(() => generateEventsLibrary(schema), throwsArgumentError);
    });
  });
}
