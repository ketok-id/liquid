import '../model/liquid_message.dart';

/// One pending delivery attempt for a specific sink.
class QueuedEntry {
  /// Creates a queue entry.
  QueuedEntry({
    required this.id,
    required this.sinkId,
    required this.message,
    this.attempts = 0,
    DateTime? nextAttemptAt,
    DateTime? enqueuedAt,
  })  : nextAttemptAt = nextAttemptAt ?? DateTime.now(),
        enqueuedAt = enqueuedAt ?? DateTime.now();

  /// Stable id used for remove/update in the store.
  final String id;

  /// Target [LiquidSink.id].
  final String sinkId;

  /// The message to deliver.
  final LiquidMessage message;

  /// How many times delivery has already failed.
  final int attempts;

  /// Earliest time this entry may be retried.
  final DateTime nextAttemptAt;

  /// When the entry first entered the queue.
  final DateTime enqueuedAt;

  /// Whether this entry is due for another attempt.
  bool isDue([DateTime? now]) => !nextAttemptAt.isAfter(now ?? DateTime.now());

  /// Copy with updated retry metadata.
  QueuedEntry copyWith({
    int? attempts,
    DateTime? nextAttemptAt,
  }) {
    return QueuedEntry(
      id: id,
      sinkId: sinkId,
      message: message,
      attempts: attempts ?? this.attempts,
      nextAttemptAt: nextAttemptAt ?? this.nextAttemptAt,
      enqueuedAt: enqueuedAt,
    );
  }

  /// Serializes for persistence.
  Map<String, Object?> toJson() => {
        'id': id,
        'sinkId': sinkId,
        'message': message.toJson(),
        'attempts': attempts,
        'nextAttemptAt': nextAttemptAt.toIso8601String(),
        'enqueuedAt': enqueuedAt.toIso8601String(),
      };

  /// Restores from [toJson].
  factory QueuedEntry.fromJson(Map<String, Object?> json) {
    final messageRaw = Map<String, Object?>.from(json['message']! as Map);
    return QueuedEntry(
      id: json['id']! as String,
      sinkId: json['sinkId']! as String,
      message: LiquidMessage.fromJson(messageRaw),
      attempts: json['attempts']! as int,
      nextAttemptAt: DateTime.parse(json['nextAttemptAt']! as String),
      enqueuedAt: DateTime.parse(json['enqueuedAt']! as String),
    );
  }
}
