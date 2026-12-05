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
  'sessionReplay',
};

/// Names that convert cleanly into a Dart identifier and cannot break out of
/// the string literal or doc comment they are emitted into.
final _namePattern = RegExp(r'^[A-Za-z][A-Za-z0-9_\- ]*$');

/// A conservative subset of Dart type syntax: an identifier, optional generic
/// arguments, optional trailing `?`. Deliberately narrow — the type string is
/// interpolated straight into a field declaration.
final _typePattern =
    RegExp(r'^[A-Za-z_][A-Za-z0-9_]*(\s*<[A-Za-z0-9_,<>?\s]+>)?\s*\??$');

/// The types a property default may be declared for, mapped to a check that
/// the YAML value fits it.
final _defaultTypes = <String, bool Function(Object)>{
  'String': (v) => v is String,
  'int': (v) => v is int,
  'double': (v) => v is num && v.isFinite,
  'num': (v) => v is num && v.isFinite,
  'bool': (v) => v is bool,
};

/// Keys allowed in the map form of a property.
const _propertyKeys = <String>{'type', 'default'};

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
///       coupon: String? = '-'   # sent as '-' when null
///       item_count:             # map form of the same
///         type: int?
///         default: 0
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
        final (typeRaw, defaultNode) = _splitTypeAndDefault(
          p.value,
          eventName: name,
          propName: propName,
        );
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
        final defaultValue = defaultNode == null
            ? null
            : _validateDefault(
                defaultNode.value,
                type: type,
                optional: optional,
                eventName: name,
                propName: propName,
              );
        properties.add(
          EventProperty(
            name: propName,
            type: type,
            required: !optional,
            defaultValue: defaultValue,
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

/// A property default as parsed from YAML. Wrapped so that "no default" and
/// an explicit `default: null` stay distinguishable.
class _DefaultNode {
  const _DefaultNode(this.value);

  final Object? value;
}

/// Splits a property value into its type string and optional default.
///
/// Accepts the scalar form `Type`, the shorthand `Type? = value`, and the map
/// form `{type: Type?, default: value}`.
(String, _DefaultNode?) _splitTypeAndDefault(
  Object? node, {
  required String eventName,
  required String propName,
}) {
  if (node is YamlMap) {
    final unknown = node.keys
        .map((k) => k.toString())
        .where((k) => !_propertyKeys.contains(k))
        .toList();
    if (unknown.isNotEmpty) {
      throw FormatException(
        'Property "$propName" on event "$eventName" has unknown key(s) '
        '${unknown.join(', ')}. Expected: type, default.',
      );
    }
    final type = node['type'];
    if (type is! String) {
      throw FormatException(
        'Property "$propName" on event "$eventName" needs a "type:" string.',
      );
    }
    return (
      type.trim(),
      node.containsKey('default') ? _DefaultNode(node['default']) : null,
    );
  }

  final raw = node.toString().trim();
  final eq = raw.indexOf('=');
  if (eq < 0) return (raw, null);
  final source = raw.substring(eq + 1).trim();
  if (source.isEmpty) {
    throw FormatException(
      'Property "$propName" on event "$eventName" has "=" but no default '
      'value.',
    );
  }
  final Object? value;
  try {
    value = loadYaml(source);
  } on YamlException catch (e) {
    throw FormatException(
      'Property "$propName" on event "$eventName" has a default that is not '
      'a YAML scalar: ${e.message}',
    );
  }
  return (raw.substring(0, eq).trim(), _DefaultNode(value));
}

/// Checks a default against the property's declared type and returns it in
/// the form the generator emits (an int default on a `double` becomes a
/// double).
Object _validateDefault(
  Object? value, {
  required String type,
  required bool optional,
  required String eventName,
  required String propName,
}) {
  final where = 'Property "$propName" on event "$eventName"';
  if (!optional) {
    throw FormatException(
      '$where has a default but a non-nullable type "$type". A default '
      'replaces null, so declare the type as "$type?".',
    );
  }
  final fits = _defaultTypes[type];
  if (fits == null) {
    final known = _defaultTypes.keys.join(', ');
    throw FormatException(
      '$where has a default on type "$type". Defaults are supported for: '
      '$known.',
    );
  }
  if (value == null || !fits(value)) {
    final hint = type == 'String' ? ' Quote it, e.g. \'-\'.' : '';
    throw FormatException(
      '$where has default "$value", which is not a valid $type.$hint',
    );
  }
  if (type == 'double') return (value as num).toDouble();
  return value;
}
