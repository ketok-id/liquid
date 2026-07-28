import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:path_provider/path_provider.dart';

/// Disk-backed [JsonDeliveryStore] for native platforms.
///
/// Returns `null` under `flutter test` (no path_provider channel) and when
/// the support directory cannot be resolved.
Future<DeliveryStore?> createQueueStore() async {
  // path_provider has no binding in unit/widget tests and would hang forever.
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return null;
  }
  try {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/liquid_queue.json');
    final temp = File('${file.path}.tmp');
    return JsonDeliveryStore(
      read: () async => file.existsSync() ? file.readAsStringSync() : null,
      write: (json) async {
        temp.writeAsStringSync(json, flush: true);
        temp.renameSync(file.path);
      },
    );
  } on Object catch (error) {
    debugPrint('[liquid_example] queue store unavailable: $error');
    return null;
  }
}
