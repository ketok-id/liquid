import 'package:flutter/foundation.dart';

import '../sink/liquid_sink.dart';
import 'consent_category.dart';

/// The state of consent for a [ConsentCategory].
enum ConsentStatus {
  /// The user has not decided yet.
  unknown,

  /// The user has granted consent.
  granted,

  /// The user has denied (or revoked) consent.
  denied,
}

/// Declarative configuration for the consent gate.
///
/// This is liquid's flagship feature: it makes GDPR-style *opt-in* the default
/// so that no analytics leave the device until the user agrees. You describe
/// which sinks belong to which category, whether consent is opt-in or opt-out,
/// and what to do with events emitted before the user decides.
@immutable
class ConsentPolicy {
  /// Creates a consent policy.
  const ConsentPolicy({
    this.requireOptIn = true,
    this.map = const {},
    this.bufferUntilDecision = true,
    this.maxBuffer = 200,
    this.defaults = const {},
  });

  /// A permissive policy: everything is treated as granted. Use only where you
  /// have a lawful basis that does not require opt-in.
  static const ConsentPolicy allowAll = ConsentPolicy(requireOptIn: false);

  /// When `true` (default), a category whose status is [ConsentStatus.unknown]
  /// is treated as denied — nothing is sent until the user opts in. When
  /// `false`, unknown is treated as granted (opt-out).
  final bool requireOptIn;

  /// Maps a category to the ids of the sinks that belong to it.
  ///
  /// Once this map is non-empty it acts as an explicit allowlist: a category
  /// with no entry reaches **no** sink. Leave it empty to disable category
  /// routing and let every capable sink receive everything.
  final Map<ConsentCategory, List<String>> map;

  /// When `true`, events emitted while a category is still [ConsentStatus.unknown]
  /// are buffered and replayed if/when the user grants consent (up to
  /// [maxBuffer]). When `false`, such events are dropped.
  final bool bufferUntilDecision;

  /// The maximum number of buffered messages to retain (oldest dropped first).
  final int maxBuffer;

  /// Optional initial status per category (e.g. seed from stored preferences).
  final Map<ConsentCategory, ConsentStatus> defaults;
}

/// Holds and mutates consent state, and answers the delivery questions the
/// client asks: is a category decided, and may a given sink receive it.
///
/// Extends [ChangeNotifier] so a consent banner can rebuild and so the client
/// can replay buffered events the moment consent changes.
class ConsentController extends ChangeNotifier {
  /// Creates a controller seeded from [policy]'s defaults.
  ConsentController(this.policy) {
    _status.addAll(policy.defaults);
  }

  /// The policy this controller enforces.
  final ConsentPolicy policy;

  final Map<ConsentCategory, ConsentStatus> _status = {};

  /// The status of [category]. [ConsentCategory.necessary] is always granted.
  ConsentStatus statusOf(ConsentCategory category) {
    if (category == ConsentCategory.necessary) return ConsentStatus.granted;
    return _status[category] ?? ConsentStatus.unknown;
  }

  /// Whether the user has made a decision (granted or denied) for [category].
  bool isDecided(ConsentCategory category) =>
      statusOf(category) != ConsentStatus.unknown;

  /// Grants consent for [category].
  void grant(ConsentCategory category) => _set(category, ConsentStatus.granted);

  /// Denies (or revokes) consent for [category].
  void deny(ConsentCategory category) => _set(category, ConsentStatus.denied);

  /// Grants every non-necessary category.
  void grantAll() => _setAll(ConsentStatus.granted);

  /// Denies every non-necessary category.
  void denyAll() => _setAll(ConsentStatus.denied);

  /// Clears all decisions back to [ConsentStatus.unknown].
  void reset() {
    if (_status.isEmpty) return;
    _status.clear();
    notifyListeners();
  }

  /// Whether a message of [category] should be delivered right now.
  ///
  /// Returns [ConsentStatus.granted] to deliver, [ConsentStatus.denied] to drop,
  /// and [ConsentStatus.unknown] to buffer/hold.
  ConsentStatus decisionFor(ConsentCategory category) {
    final status = statusOf(category);
    if (status == ConsentStatus.unknown && !policy.requireOptIn) {
      return ConsentStatus.granted; // opt-out: unknown means allowed
    }
    return status;
  }

  /// Whether [sink] is eligible to receive events of [category], per the
  /// category→sink map. Necessary events go to every capable sink.
  ///
  /// A non-empty [ConsentPolicy.map] is an **explicit allowlist**: a category
  /// with no entry routes to no sink at all. This fails closed, so forgetting
  /// to map a category withholds data rather than broadcasting it everywhere.
  ///
  /// An entirely empty map means category routing is not configured, and every
  /// capable sink is eligible — this is what [ConsentPolicy.allowAll] and the
  /// default policy rely on.
  bool sinkAllowed(LiquidSink sink, ConsentCategory category) {
    if (category == ConsentCategory.necessary) return true;
    if (policy.map.isEmpty) return true; // routing not configured at all
    final ids = policy.map[category];
    if (ids == null || ids.isEmpty) {
      _warnUnmapped(category);
      return false; // fail closed
    }
    return ids.contains(sink.id);
  }

  final Set<ConsentCategory> _warnedUnmapped = {};

  /// Warns once per category, in debug only, so a fail-closed drop is visible
  /// instead of silent.
  void _warnUnmapped(ConsentCategory category) {
    assert(() {
      if (_warnedUnmapped.add(category)) {
        debugPrint(
          '[liquid] ConsentPolicy.map has no entry for "${category.name}", so '
          'events in that category reach no sink. Add an entry for it, or '
          'leave the map empty to disable category routing entirely.',
        );
      }
      return true;
    }());
  }

  void _set(ConsentCategory category, ConsentStatus status) {
    if (category == ConsentCategory.necessary) return;
    if (_status[category] == status) return;
    _status[category] = status;
    notifyListeners();
  }

  void _setAll(ConsentStatus status) {
    var changed = false;
    for (final category in ConsentCategory.values) {
      if (category == ConsentCategory.necessary) continue;
      if (_status[category] != status) {
        _status[category] = status;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }
}
