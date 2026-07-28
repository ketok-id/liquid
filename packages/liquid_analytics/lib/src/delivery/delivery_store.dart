import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'queued_entry.dart';

/// Persistence backend for the offline delivery queue.
///
/// The default is [InMemoryDeliveryStore]. For disk durability, use
/// [JsonDeliveryStore] with load/save callbacks (e.g. file or
/// `shared_preferences`).
abstract class DeliveryStore {
  /// Loads every pending entry (order preserved).
  Future<List<QueuedEntry>> load();

  /// Replaces the stored queue with [entries].
  Future<void> save(List<QueuedEntry> entries);
}

/// Process-local queue — lost on process death. Fine for tests and as the
/// default when the host app has not configured persistence.
class InMemoryDeliveryStore implements DeliveryStore {
  final List<QueuedEntry> _entries = [];

  @override
  Future<List<QueuedEntry>> load() async => List.unmodifiable(_entries);

  @override
  Future<void> save(List<QueuedEntry> entries) async {
    _entries
      ..clear()
      ..addAll(entries);
  }
}

/// JSON blob store driven by host-provided callbacks.
///
/// ```dart
/// final file = File('${dir.path}/liquid_queue.json');
/// final temp = File('${file.path}.tmp');
/// JsonDeliveryStore(
///   read: () async => file.existsSync() ? file.readAsStringSync() : null,
///   // Write to a sibling and rename: rename is atomic, so a process kill
///   // cannot leave a half-written queue behind.
///   write: (json) async {
///     temp.writeAsStringSync(json, flush: true);
///     temp.renameSync(file.path);
///   },
/// );
/// ```
///
/// **What you are storing.** Queue entries hold the full message — properties,
/// traits and context — so this file contains whatever personal data the app
/// tracks, in plain text, until the queue drains. Choose where it lives
/// accordingly:
///
/// - Keep it out of automatic backups. On iOS the documents directory is
///   copied to iCloud, which moves the data off the device; prefer application
///   support and set `NSURLIsExcludedFromBackupKey`.
/// - Consider encrypted storage (`flutter_secure_storage` and friends) when
///   the events carry anything sensitive.
/// - Nothing prunes the file on a schedule. Entries leave when they deliver,
///   when [DeliveryOptions.maxAttempts] is exhausted, or when consent for
///   them is revoked — a queue that never drains keeps its contents.
class JsonDeliveryStore implements DeliveryStore {
  /// Creates a store backed by opaque string read/write.
  JsonDeliveryStore({
    required this.read,
    required this.write,
  });

  /// Returns the raw JSON string, or `null` / empty when nothing is stored.
  final FutureOr<String?> Function() read;

  /// Persists the raw JSON string.
  final FutureOr<void> Function(String json) write;

  /// Reads the stored queue, skipping anything it cannot decode.
  ///
  /// A stored queue is untrusted input: the write may have been truncated by a
  /// process kill or a full disk, and a queue written by an earlier version of
  /// the app can name an enum value this version no longer has. Neither may
  /// throw — this runs inside [Liquid.init], so an exception here would fail
  /// the app's startup on every launch, permanently, since the bad blob is
  /// never rewritten. Dropping unreadable analytics is always the better
  /// trade.
  @override
  Future<List<QueuedEntry>> load() async {
    final raw = await read();
    if (raw == null || raw.isEmpty) return const [];

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (error) {
      debugPrint('[liquid] queue store is not valid JSON, discarding: $error');
      return const [];
    }
    if (decoded is! List) return const [];

    final entries = <QueuedEntry>[];
    var skipped = 0;
    for (final item in decoded) {
      if (item is! Map) {
        skipped++;
        continue;
      }
      try {
        entries.add(QueuedEntry.fromJson(Map<String, Object?>.from(item)));
      } on Object {
        skipped++; // malformed, or written by an incompatible version
      }
    }
    if (skipped > 0) {
      debugPrint('[liquid] discarded $skipped unreadable queue entries');
    }
    return entries;
  }

  @override
  Future<void> save(List<QueuedEntry> entries) async {
    final encoded = jsonEncode([
      for (final e in entries) e.toJson(),
    ]);
    await write(encoded);
  }
}
