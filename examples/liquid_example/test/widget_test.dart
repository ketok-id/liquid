import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_analytics/liquid_analytics.dart';
import 'package:liquid_example/analytics/app_liquid.dart';
import 'package:liquid_example/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('home renders shop catalog and consent flow', (tester) async {
    await AppLiquid.init();
    addTearDown(() async {
      await AppLiquid.dispose();
    });

    await tester.pumpWidget(const LiquidExampleApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('liquid shop'), findsOneWidget);
    expect(find.text('Ceramic mug'), findsOneWidget);
    expect(find.textContaining('Pipeline snapshot'), findsOneWidget);

    final accept = find.text('Accept analytics');
    expect(accept, findsOneWidget);
    await tester.tap(accept);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      AppLiquid.client.consent.statusOf(ConsentCategory.analytics),
      ConsentStatus.granted,
    );
  });
}
