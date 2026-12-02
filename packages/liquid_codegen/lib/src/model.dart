/// A single property on a generated event.
class EventProperty {
  /// Creates a property definition.
  const EventProperty({
    required this.name,
    required this.type,
    required this.required,
    this.defaultValue,
  });

  /// Snake or camel case name from YAML (emitted as camelCase field).
  final String name;

  /// Dart type string (`String`, `int`, `double`, `bool`, `Object?`, …).
  final String type;

  /// Whether the constructor requires this property.
  final bool required;

  /// Value sent in place of `null` for an optional property: a [String],
  /// [int], [double] or [bool]. When `null`, a `null` value is left out of
  /// [LiquidEvent.properties] instead.
  final Object? defaultValue;

  /// Field name in camelCase.
  String get fieldName => _toCamelCase(name);

  /// Map key for [LiquidEvent.properties] (original snake preferred).
  String get mapKey => name.contains('_') ? name : _toSnakeCase(name);
}

/// One event definition from YAML.
class EventDefinition {
  /// Creates an event definition.
  const EventDefinition({
    required this.name,
    required this.properties,
    this.category = 'analytics',
  });

  /// Event name (snake_case recommended).
  final String name;

  /// Consent category name.
  final String category;

  /// Event properties.
  final List<EventProperty> properties;

  /// PascalCase class name.
  String get className => _toPascalCase(name);
}

/// Full schema loaded from YAML.
class EventSchema {
  /// Creates a schema.
  const EventSchema({required this.events, this.libraryDoc});

  /// Events to generate.
  final List<EventDefinition> events;

  /// Optional library doc comment.
  final String? libraryDoc;
}

String _toCamelCase(String input) {
  final parts = input.split(RegExp(r'[_\-\s]+'));
  if (parts.isEmpty) return input;
  final first = parts.first.toLowerCase();
  final rest = parts.skip(1).map((p) {
    if (p.isEmpty) return p;
    return p[0].toUpperCase() + p.substring(1).toLowerCase();
  });
  return first + rest.join();
}

String _toPascalCase(String input) {
  final camel = _toCamelCase(input);
  if (camel.isEmpty) return camel;
  return camel[0].toUpperCase() + camel.substring(1);
}

String _toSnakeCase(String input) {
  return input
      .replaceAllMapped(
        RegExp(r'[A-Z]'),
        (m) => '_${m.group(0)!.toLowerCase()}',
      )
      .replaceFirst(RegExp(r'^_'), '');
}
