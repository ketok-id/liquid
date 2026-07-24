/// Normalizes liquid's property maps into values Mixpanel's platform channel
/// can serialize.
///
/// Mixpanel is permissive compared with Firebase: event names are unconstrained
/// and properties may be nested objects, lists, booleans and numbers. The
/// mapper drops `null` values and converts a few Dart types the message codec
/// does not handle on its own — `DateTime` and `Enum` — recursively through
/// nested maps and lists.
///
/// Being a pure transform, it is fully unit-testable without a live Mixpanel
/// project.
class MixpanelPropertyMapper {
  /// Creates a mapper.
  const MixpanelPropertyMapper();

  /// Converts a liquid property/trait map into a Mixpanel-safe
  /// `Map<String, dynamic>`, dropping keys whose values cannot be represented.
  Map<String, dynamic> mapProperties(Map<String, Object?> input) {
    final result = <String, dynamic>{};
    for (final entry in input.entries) {
      final converted = convertValue(entry.value);
      if (converted != null) result[entry.key] = converted;
    }
    return result;
  }

  /// Converts [value] into a serializable form, or `null` to drop it.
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
        final out = <String, dynamic>{};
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

  /// Converts a trait map into string values for Mixpanel Group Analytics.
  ///
  /// [MixpanelGroup.set] only accepts [String] values, so every non-null
  /// property is coerced with [Object.toString] after [convertValue].
  Map<String, String> mapGroupProperties(Map<String, Object?> input) {
    final result = <String, String>{};
    for (final entry in input.entries) {
      final converted = convertValue(entry.value);
      if (converted == null) continue;
      result[entry.key] = converted.toString();
    }
    return result;
  }
}
