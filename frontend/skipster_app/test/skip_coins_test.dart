import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skipster_app/shared/widgets/skip_coins.dart';

void main() {
  testWidgets('SkipCoins muestra +1 al ganar y −1 al gastar', (tester) async {
    Future<void> pump(int count, int used) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SkipCoins(count: count, used: used, showUsed: true),
        ),
      ),
    );
    await pump(0, 0);
    expect(find.text('×0'), findsOneWidget);
    await pump(1, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('+1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('+1'), findsNothing);
    await pump(0, 1);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('−1'), findsOneWidget);
    expect(find.text('usadas: 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
}
