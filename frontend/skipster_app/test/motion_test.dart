import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skipster_app/shared/widgets/motion.dart';

Widget _host(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  const box = SizedBox(key: Key('box'), width: 40, height: 40);

  testWidgets('Shake con trigger desplaza y termina en reposo', (t) async {
    Widget build(int trigger) => _host(Shake(trigger: trigger, child: box));
    await t.pumpWidget(build(0));
    final rest = t.getCenter(find.byKey(const Key('box')));
    await t.pumpWidget(build(1));
    await t.pump(const Duration(milliseconds: 60));
    expect(t.getCenter(find.byKey(const Key('box'))), isNot(rest));
    await t.pumpAndSettle();
    expect(t.getCenter(find.byKey(const Key('box'))), rest);
  });

  testWidgets('Shake respeta disableAnimations', (t) async {
    Widget build(int trigger) =>
        _host(Shake(trigger: trigger, child: box), reduce: true);
    await t.pumpWidget(build(0));
    final rest = t.getCenter(find.byKey(const Key('box')));
    await t.pumpWidget(build(1));
    await t.pump(const Duration(milliseconds: 60));
    expect(t.getCenter(find.byKey(const Key('box'))), rest);
  });

  testWidgets('Shake periódico cancela su timer al desmontar', (t) async {
    await t.pumpWidget(
      _host(Shake(every: const Duration(seconds: 1), child: box)),
    );
    await t.pump(const Duration(seconds: 1));
    await t.pumpWidget(_host(const SizedBox()));
  });

  testWidgets('Stamp parte ampliado y termina en escala 1', (t) async {
    await t.pumpWidget(_host(const Stamp(child: box)));
    await t.pump(const Duration(milliseconds: 50));
    expect(t.getSize(find.byKey(const Key('box'))).width, greaterThan(0));
    await t.pumpAndSettle();
    expect(t.getRect(find.byKey(const Key('box'))).width, 40);
  });

  testWidgets('Stamp con disableAnimations no anima', (t) async {
    await t.pumpWidget(_host(const Stamp(child: box), reduce: true));
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('PopIn escalona y termina visible', (t) async {
    await t.pumpWidget(
      _host(const PopIn(delay: Duration(milliseconds: 200), child: box)),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('box')), findsOneWidget);
  });

  testWidgets('SlamIn cae y reposa; con reduce no anima', (t) async {
    await t.pumpWidget(_host(const SlamIn(child: box)));
    await t.pump(const Duration(milliseconds: 50));
    final early = t.getCenter(find.byKey(const Key('box'))).dy;
    await t.pumpAndSettle();
    expect(early, lessThan(t.getCenter(find.byKey(const Key('box'))).dy));
    await t.pumpWidget(_host(const SlamIn(child: box), reduce: true));
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('Squash no rompe el tap y termina', (t) async {
    var taps = 0;
    await t.pumpWidget(
      _host(
        Squash(
          child: FilledButton(onPressed: () => taps++, child: const Text('ok')),
        ),
      ),
    );
    await t.tap(find.text('ok'));
    await t.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('LightningFlash y ConfettiBurst terminan sin errores', (t) async {
    await t.pumpWidget(_host(const LightningFlash(child: Text('x'))));
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    await t.pumpWidget(_host(const SizedBox.expand(child: ConfettiBurst())));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await t.pumpWidget(
      _host(const LightningFlash(child: Text('x')), reduce: true),
    );
    expect(t.hasRunningAnimations, isFalse);
  });

  test(
    'intensidad del rayo: 0 en los extremos, pico en el segundo destello',
    () {
      expect(LightningPainter.intensity(0), 0);
      expect(LightningPainter.intensity(1), 0);
      expect(LightningPainter.intensity(0.34), 1);
    },
  );
}
