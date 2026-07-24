import 'package:yaml/yaml.dart';

import 'model.dart';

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
    final value = entry.value;
    if (value is! YamlMap && value != null) {
      throw FormatException('Event "$name" must be a map.');
    }
    final map = value is YamlMap ? value : YamlMap();
    final category = map['category']?.toString() ?? 'analytics';
    final propsNode = map['properties'];
    final properties = <EventProperty>[];
    if (propsNode is YamlMap) {
      for (final p in propsNode.entries) {
        final propName = p.key.toString();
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
