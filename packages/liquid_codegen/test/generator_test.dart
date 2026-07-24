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
}
