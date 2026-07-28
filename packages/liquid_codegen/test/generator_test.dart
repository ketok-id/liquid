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
}
