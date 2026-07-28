import 'package:yaml/yaml.dart';

import 'model.dart';

/// The consent categories `liquid_analytics` defines.
///
/// Mirrored as strings because this package deliberately does not depend on
/// the core one. Keep in sync with `ConsentCategory`; an unknown value used to
/// reach the generator untouched and emit a Dart file that would not compile.
const _knownCategories = <String>{
  'necessary',
  'analytics',
  'marketing',
  'personalization',
};

/// Names that convert cleanly into a Dart identifier and cannot break out of
/// the string literal or doc comment they are emitted into.
final _namePattern = RegExp(r'^[A-Za-z][A-Za-z0-9_\- ]*$');

/// A conservative subset of Dart type syntax: an identifier, optional generic
/// arguments, optional trailing `?`. Deliberately narrow — the type string is
/// interpolated straight into a field declaration.
final _typePattern =
    RegExp(r'^[A-Za-z_][A-Za-z0-9_]*(\s*<[A-Za-z0-9_,<>?\s]+>)?\s*\??$');

/// Parses a liquid events YAML document into an [EventSchema].
///
/// Expected shape:
/// ```yaml
/// events:
///   checkout_started:
///     category: analytics   # optional
///     properties:
///       cart_value: double
///       is_gift: bool?      # trailing ? = optional
/// ```
EventSchema parseEventSchema(String source) {
  final yaml = loadYaml(source);
  if (yaml is! YamlMap) {
    throw FormatException('Root of events YAML must be a map.');
  }
  final eventsNode = yaml['events'];
  if (eventsNode is! YamlMap) {
    throw FormatException('Missing top-level "events:" map.');
  }

  final events = <EventDefinition>[];
  for (final entry in eventsNode.entries) {
    final name = entry.key.toString();
    if (!_namePattern.hasMatch(name)) {
      throw FormatException(
        'Event name "$name" must start with a letter and contain only '
        'letters, digits, underscores, hyphens or spaces.',
      );
    }
    final value = entry.value;
    if (value is! YamlMap && value != null) {
      throw FormatException('Event "$name" must be a map.');
    }
    final map = value is YamlMap ? value : YamlMap();
    final category = map['category']?.toString() ?? 'analytics';
    if (!_knownCategories.contains(category)) {
      final known = (_knownCategories.toList()..sort()).join(', ');
      throw FormatException(
        'Event "$name" has unknown category "$category". Expected one of: '
        '$known.',
      );
    }
    final propsNode = map['properties'];
    final properties = <EventProperty>[];
    if (propsNode is YamlMap) {
      for (final p in propsNode.entries) {
        final propName = p.key.toString();
        if (!_namePattern.hasMatch(propName)) {
          throw FormatException(
            'Property name "$propName" on event "$name" must start with a '
            'letter and contain only letters, digits, underscores, hyphens '
            'or spaces.',
          );
        }
        final typeRaw = p.value.toString().trim();
        final optional = typeRaw.endsWith('?');
        final type = optional
            ? typeRaw.substring(0, typeRaw.length - 1).trim()
            : typeRaw;
        if (type.isEmpty) {
          throw FormatException(
            'Property "$propName" on event "$name" needs a type.',
          );
        }
        if (!_typePattern.hasMatch(type)) {
          throw FormatException(
            'Property "$propName" on event "$name" has an unsupported type '
            '"$type". Expected a Dart type such as String, int, double, bool '
            'or List<String>.',
          );
        }
        properties.add(
          EventProperty(
            name: propName,
            type: type,
            required: !optional,
          ),
        );
      }
    }
    events.add(
      EventDefinition(
        name: name,
        category: category,
        properties: properties,
      ),
    );
  }

  final doc = yaml['doc']?.toString();
  return EventSchema(events: events, libraryDoc: doc);
}
