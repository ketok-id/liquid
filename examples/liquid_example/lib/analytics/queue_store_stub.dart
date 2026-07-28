import 'package:liquid_analytics/liquid_analytics.dart';

/// Web / non-IO platforms have no file-backed queue in this demo.
Future<DeliveryStore?> createQueueStore() async => null;
