import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/shared/widgets/countdown.dart';

void main() {
  testWidgets('corrige el desfase del reloj local con serverNow', (
    tester,
  ) async {
    // Reloj local 5 min adelantado respecto del servidor: sin corrección mostraría 0s.
    var local = 1000000000000 + 300000;
    Widget build() => MaterialApp(
      home: Countdown(
        endsAt: 1000000030000,
        serverNow: 1000000000000,
        nowMs: () => local,
      ),
    );
    await tester.pumpWidget(build());
    expect(find.text('30s'), findsOneWidget);
    local += 12500;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('18s'), findsOneWidget);
    local += 60000;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('0s'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('últimos 10s: late y se detiene; con reduce no anima', (
    tester,
  ) async {
    Widget build({required bool reduce}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Countdown(
          endsAt: 1000000008000,
          serverNow: 1000000000000,
          nowMs: () => 1000000000000,
        ),
      ),
    );
    await tester.pumpWidget(build(reduce: false));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(build(reduce: true));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
