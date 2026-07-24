import 'package:segment_analytics/event.dart';

/// Normalizes liquid's property maps into values Segment's Spec-shaped client
/// accepts.
///
/// Segment is permissive: event properties are free-form maps, and user/group
/// traits support reserved fields plus a `custom` bag. This mapper drops
/// `null`s, converts `DateTime` / `Enum`, and peels known reserved trait keys
/// into [UserTraits] / [GroupTraits] typed fields.
///
/// Being a pure transform, it is fully unit-testable without a live Segment
/// workspace.
class SegmentPropertyMapper {
  /// Creates a mapper.
  const SegmentPropertyMapper();

  /// Converts a liquid property map into a Segment-safe `Map<String, dynamic>`.
  Map<String, dynamic> mapProperties(Map<String, Object?> input) {
    final result = <String, dynamic>{};
    for (final entry in input.entries) {
      final converted = convertValue(entry.value);
      if (converted != null) result[entry.key] = converted;
    }
    return result;
  }

  /// Converts [value] into a serializable form, or `null` to drop it.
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

  /// Builds Segment [UserTraits] from liquid identify traits.
  ///
  /// Reserved Spec keys (`email`, `name`, …) land on typed fields; everything
  /// else goes under [UserTraits.custom]. Returns `null` when there is nothing
  /// to send.
  UserTraits? mapUserTraits(Map<String, Object?> input) {
    final mapped = mapProperties(input);
    if (mapped.isEmpty) return null;

    final custom = Map<String, dynamic>.from(mapped);
    return UserTraits(
      age: _takeInt(custom, 'age'),
      avatar: _takeString(custom, 'avatar'),
      birthday: _takeString(custom, 'birthday'),
      createdAt: _takeString(custom, 'createdAt'),
      description: _takeString(custom, 'description'),
      email: _takeString(custom, 'email'),
      firstName: _takeString(custom, 'firstName'),
      gender: _takeString(custom, 'gender'),
      id: _takeString(custom, 'id'),
      lastName: _takeString(custom, 'lastName'),
      name: _takeString(custom, 'name'),
      phone: _takeString(custom, 'phone'),
      title: _takeString(custom, 'title'),
      username: _takeString(custom, 'username'),
      website: _takeString(custom, 'website'),
      custom: custom,
    );
  }

  /// Builds Segment [GroupTraits] from liquid group traits.
  GroupTraits? mapGroupTraits(Map<String, Object?> input) {
    final mapped = mapProperties(input);
    if (mapped.isEmpty) return null;

    final custom = Map<String, dynamic>.from(mapped);
    return GroupTraits(
      avatar: _takeString(custom, 'avatar'),
      createdAt: _takeString(custom, 'createdAt'),
      description: _takeString(custom, 'description'),
      email: _takeString(custom, 'email'),
      employees: _takeString(custom, 'employees'),
      id: _takeString(custom, 'id'),
      industry: _takeString(custom, 'industry'),
      name: _takeString(custom, 'name'),
      phone: _takeString(custom, 'phone'),
      plan: _takeString(custom, 'plan'),
      website: _takeString(custom, 'website'),
      custom: custom,
    );
  }

  String? _takeString(Map<String, dynamic> map, String key) {
    final value = map.remove(key);
    if (value == null) return null;
    return value is String ? value : value.toString();
  }

  int? _takeInt(Map<String, dynamic> map, String key) {
    final value = map.remove(key);
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }
}
