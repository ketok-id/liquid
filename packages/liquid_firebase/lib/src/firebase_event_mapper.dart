/// Converts liquid's flexible event data into shapes that Firebase Analytics
/// accepts, instead of letting the SDK throw or the native layer silently drop
/// events.
///
/// Firebase imposes hard constraints that liquid's [Object?] property maps do
/// not: parameter values must be a `String` or a number, names must be
/// alphanumeric/underscore and start with a letter, and there are length and
/// count limits. This mapper enforces all of that in pure Dart, so it is fully
/// unit-testable without a configured Firebase app.
class FirebaseEventMapper {
  /// Creates a mapper. The defaults match Firebase's documented limits.
  const FirebaseEventMapper({
    this.maxParameters = 25,
    this.maxNameLength = 40,
    this.maxStringValueLength = 100,
    this.maxUserPropertyNameLength = 24,
    this.maxUserPropertyValueLength = 36,
    this.boolsAsInts = true,
  });

  /// Maximum number of parameters Firebase accepts per event.
  final int maxParameters;

  /// Maximum length of an event/parameter name.
  final int maxNameLength;

  /// Maximum length of a string parameter value.
  final int maxStringValueLength;

  /// Maximum length of a user-property name.
  final int maxUserPropertyNameLength;

  /// Maximum length of a user-property value.
  final int maxUserPropertyValueLength;

  /// When `true`, booleans are encoded as `1`/`0`; otherwise as `'true'`/`'false'`.
  final bool boolsAsInts;

  static final RegExp _invalidNameChars = RegExp('[^a-zA-Z0-9_]');
  static final RegExp _leadingNonAlpha = RegExp('^[^a-zA-Z]+');

  /// Sanitizes an event, parameter, or user-property [name] to Firebase's rules:
  /// only letters/digits/underscores, must start with a letter, truncated to
  /// [limit] (defaults to [maxNameLength]). Returns `'event'` if nothing usable
  /// remains.
  String sanitizeName(String name, {int? limit}) {
    var result = name.trim().replaceAll(_invalidNameChars, '_');
    result = result.replaceFirst(_leadingNonAlpha, '');
    if (result.isEmpty) result = 'event';
    final max = limit ?? maxNameLength;
    if (result.length > max) result = result.substring(0, max);
    return result;
  }

  /// Coerces a single property [value] into a Firebase-legal value (`String` or
  /// `num`), or returns `null` if it cannot be represented (e.g. a nested list
  /// or map, which Firebase does not support).
  Object? coerceValue(Object? value) {
    switch (value) {
      case null:
        return null;
      case final num n:
        return n;
      case final bool b:
        return boolsAsInts ? (b ? 1 : 0) : b.toString();
      case final String s:
        return _truncate(s, maxStringValueLength);
      case final Enum e:
        return _truncate(e.name, maxStringValueLength);
      case final DateTime d:
        return _truncate(d.toIso8601String(), maxStringValueLength);
      default:
        return null; // lists, maps, and other types are unsupported
    }
  }

  /// Builds a Firebase-legal parameter map from arbitrary [properties]. Values
  /// that cannot be represented are dropped, names are sanitized, and the map
  /// is capped at [maxParameters].
  Map<String, Object> sanitizeParameters(Map<String, Object?> properties) {
    final result = <String, Object>{};
    for (final entry in properties.entries) {
      if (result.length >= maxParameters) break;
      final value = coerceValue(entry.value);
      if (value == null) continue;
      result[sanitizeName(entry.key)] = value;
    }
    return result;
  }

  /// Sanitizes a user-property [name] (shorter limit than event names).
  String sanitizeUserPropertyName(String name) =>
      sanitizeName(name, limit: maxUserPropertyNameLength);

  /// Converts a trait [value] into a Firebase user-property value (a truncated
  /// string), or `null` to remove the property.
  String? userPropertyValue(Object? value) {
    final coerced = coerceValue(value);
    if (coerced == null) return null;
    return _truncate(coerced.toString(), maxUserPropertyValueLength);
  }

  String _truncate(String value, int max) =>
      value.length > max ? value.substring(0, max) : value;
}
