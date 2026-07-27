import 'package:flutter/material.dart';

import 'analytics/app_liquid.dart';
import 'router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLiquid.init();
  runApp(const LiquidExampleApp());
}

/// Root widget for the liquid example.
class LiquidExampleApp extends StatefulWidget {
  /// Creates the app.
  const LiquidExampleApp({super.key});

  @override
  State<LiquidExampleApp> createState() => _LiquidExampleAppState();
}

class _LiquidExampleAppState extends State<LiquidExampleApp> {
  late final _router = createRouter();

  @override
  void dispose() {
    AppLiquid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'liquid example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B6E4F),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B6E4F),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}
