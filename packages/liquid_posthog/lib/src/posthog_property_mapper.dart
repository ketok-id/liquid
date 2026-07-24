/// Normalizes liquid's property maps into values PostHog's platform channel can
/// serialize.
///
/// PostHog is far more permissive than Firebase: event names are unconstrained
/// and properties may be nested objects, lists, booleans and numbers. The only
/// real work is dropping `null` values (PostHog's `Map<String, Object>` API is
/// non-nullable) and converting a few Dart types the message codec cannot
/// serialize on its own — `DateTime` and `Enum` — recursively through nested
/// maps and lists.
///
/// Being a pure transform, it is fully unit-testable without a live PostHog
/// project.
class PostHogPropertyMapper {
  /// Creates a mapper.
  const PostHogPropertyMapper();

  /// Converts a liquid property/trait map into a PostHog-safe
  /// `Map<String, Object>`, dropping keys whose values cannot be represented.
  Map<String, Object> mapProperties(Map<String, Object?> input) {
    final result = <String, Object>{};
    for (final entry in input.entries) {
      final converted = convertValue(entry.value);
      if (converted != null) result[entry.key] = converted;
    }
    return result;
  }

  /// Converts a single [value] into a serializable form, or `null` to drop it.
  ///
  /// Numbers, booleans and strings pass through; enums become their `.name`;
  /// `DateTime` becomes an ISO-8601 string; maps and lists are converted
  /// recursively; anything else falls back to `toString()`.
  Object? convertValue(Object? value) {
    switch (value) {
      case null:
        return null;
      case num() || bool() || String():
        return value;
      case final Enum e:
        return e.name;
      case final DateTime d:
        return d.toIso8601String();
      case final Map<Object?, Object?> map:
        final out = <String, Object>{};
        for (final entry in map.entries) {
          final converted = convertValue(entry.value);
          if (converted != null) out[entry.key.toString()] = converted;
        }
        return out;
      case final Iterable<Object?> list:
        return list.map(convertValue).whereType<Object>().toList();
      default:
        return value.toString();
    }
  }
}
