import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

/// How a liquid user id is passed to Clarity's custom user id.
///
/// Clarity shows the custom user id next to every recording and in its
/// filters, and Microsoft recommends against putting personal data in it.
/// The default, [ClarityUserIdPolicy.none], sends nothing.
@immutable
class ClarityUserIdPolicy {
  /// Never sends the user id. Recordings stay anonymous.
  const ClarityUserIdPolicy.none() : _mode = _UserIdMode.none, salt = null;

  /// Sends a salted SHA-256 hash of the user id, so recordings of the same
  /// user can be grouped without revealing who they are.
  ///
  /// Keep [salt] secret and stable: changing it splits a user's history, and
  /// a hash of a guessable id with a known salt can be reversed by guessing.
  const ClarityUserIdPolicy.hashed({required String this.salt})
    : _mode = _UserIdMode.hashed;

  /// Sends the user id unchanged. Only use this when the id is already an
  /// opaque, non-personal identifier.
  const ClarityUserIdPolicy.raw() : _mode = _UserIdMode.raw, salt = null;

  final _UserIdMode _mode;

  /// The salt prepended before hashing, for [ClarityUserIdPolicy.hashed].
  final String? salt;

  /// Returns the value to send to Clarity for [userId], or `null` to send
  /// nothing.
  String? apply(String userId) {
    if (userId.trim().isEmpty) return null;
    return switch (_mode) {
      _UserIdMode.none => null,
      _UserIdMode.raw => userId,
      _UserIdMode.hashed =>
        sha256.convert(utf8.encode('${salt!}$userId')).toString(),
    };
  }
}

enum _UserIdMode { none, hashed, raw }

/// Translates liquid message fields into values Clarity accepts, and keeps
/// personal data out of them.
///
/// Clarity rejects blank values and anything longer than 255 characters
/// (254 for custom events); this mapper trims and truncates instead of letting
/// a call silently fail. Event properties are never forwarded: Clarity custom
/// events carry only a name.
@immutable
class ClarityMessageMapper {
  /// Creates a mapper.
  ///
  /// [traitTags] is an allowlist of identify traits copied to Clarity custom
  /// tags; it is empty by default, so no trait leaves the app. [groupTagKey]
  /// names the tag that holds a `group` id; `null` (the default) means group
  /// messages are not supported. [screenNameSanitizer] replaces the default
  /// [sanitizeScreenName].
  const ClarityMessageMapper({
    this.userId = const ClarityUserIdPolicy.none(),
    this.traitTags = const {},
    this.groupTagKey,
    this.screenNameSanitizer,
  });

  /// Clarity's limit for custom tag keys and values, user ids and screen
  /// names.
  static const int maxValueLength = 255;

  /// Clarity's limit for custom event names.
  static const int maxEventLength = 254;

  /// How `identify` user ids are sent.
  final ClarityUserIdPolicy userId;

  /// Identify traits forwarded as custom tags. Everything else is dropped.
  final Set<String> traitTags;

  /// The custom tag key for `group` ids, or `null` to not support `group`.
  final String? groupTagKey;

  /// Replaces [sanitizeScreenName] when set. Return `null` to send no name.
  final String? Function(String screenName)? screenNameSanitizer;

  /// The custom event value for a `track` name, or `null` if it is blank.
  String? eventName(String? name) => _clean(name, maxEventLength);

  /// The Clarity screen name for a liquid `screen` name, or `null` to skip.
  String? screenName(String? name) {
    if (name == null) return null;
    final sanitizer = screenNameSanitizer ?? sanitizeScreenName;
    return _clean(sanitizer(name), maxValueLength);
  }

  /// The Clarity custom user id for [id], per [userId], or `null` to skip.
  String? customUserId(String? id) {
    if (id == null) return null;
    return _clean(userId.apply(id), maxValueLength);
  }

  /// The custom tags to set for identify [traits]: allowlisted, scalar,
  /// non-blank values only, truncated to Clarity's limits.
  Map<String, String> tagsForTraits(Map<String, Object?> traits) {
    if (traitTags.isEmpty) return const {};
    final tags = <String, String>{};
    for (final entry in traits.entries) {
      if (!traitTags.contains(entry.key)) continue;
      final value = entry.value;
      if (value is! String && value is! num && value is! bool) continue;
      final key = _clean(entry.key, maxValueLength);
      final text = _clean(value.toString(), maxValueLength);
      if (key != null && text != null) tags[key] = text;
    }
    return tags;
  }

  /// The value for the [groupTagKey] tag, or `null` to skip.
  String? groupId(String? id) =>
      groupTagKey == null ? null : _clean(id, maxValueLength);

  static String? _clean(String? value, int max) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.length <= max ? trimmed : trimmed.substring(0, max);
  }
}

final _numeric = RegExp(r'^\d+$');
final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
final _longHex = RegExp(r'^[0-9a-fA-F]{16,}$');

/// The default screen-name sanitizer.
///
/// Route paths often carry identifiers, and Clarity shows screen names on
/// every recording and uses them to split sessions into pages. This drops any
/// query string or fragment and replaces path segments that look like ids
/// (all digits, UUIDs, long hex strings, or anything containing `@`) with
/// `:id`, so `/users/8812/orders?ref=mail` becomes `/users/:id/orders`.
String sanitizeScreenName(String name) {
  var path = name;
  final cut = path.indexOf(RegExp('[?#]'));
  if (cut >= 0) path = path.substring(0, cut);
  return path
      .split('/')
      .map(
        (segment) =>
            _numeric.hasMatch(segment) ||
                _uuid.hasMatch(segment) ||
                _longHex.hasMatch(segment) ||
                segment.contains('@')
            ? ':id'
            : segment,
      )
      .join('/');
}
