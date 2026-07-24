import 'dart:async';
import 'dart:convert';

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
/// Example with a file path:
///
/// ```dart
/// final file = File('${dir.path}/liquid_queue.json');
/// JsonDeliveryStore(
///   read: () async => file.existsSync() ? file.readAsStringSync() : null,
///   write: (json) async => file.writeAsStringSync(json),
/// );
/// ```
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

  @override
  Future<List<QueuedEntry>> load() async {
    final raw = await read();
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map) QueuedEntry.fromJson(Map<String, Object?>.from(item)),
    ];
  }

  @override
  Future<void> save(List<QueuedEntry> entries) async {
    final encoded = jsonEncode([
      for (final e in entries) e.toJson(),
    ]);
    await write(encoded);
  }
}
