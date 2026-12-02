import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/features/team/timeline_view.dart';
import 'package:skipster_app/models/models.dart';

import 'fixtures.dart';

List<TimelineCard> _cards(List<int> years) => [
  for (final (i, y) in years.indexed)
    TimelineCard.fromJson(card(id: 'c$i', year: y)),
];

Future<List<int>> _pump(
  WidgetTester tester,
  List<int> years, {
  double width = 400,
  bool interactive = true,
  int? selected,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  final taps = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TimelineView(
            cards: _cards(years),
            interactive: interactive,
            selectedSlot: selected,
            onSelect: taps.add,
          ),
        ),
      ),
    ),
  );
  return taps;
}

void main() {
  for (final n in [1, 2, 5]) {
    testWidgets(
      '$n cartas: Antes a la izquierda y Después a la derecha de la tarjeta',
      (tester) async {
        final years = [for (var i = 0; i < n; i++) 1970 + i * 10];
        final taps = await _pump(tester, years);
        expect(find.text('Colocar aquí'), findsNothing);
        expect(find.text('Antes'), findsNothing);
        for (var i = 0; i < n; i++) {
          await tester.tap(find.byKey(Key('card-$i')));
          await tester.pumpAndSettle();
          // Solo una tarjeta con flechas abiertas.
          expect(find.text('Antes'), findsOneWidget);
          expect(find.text('Después'), findsOneWidget);
          final card = tester.getRect(find.byKey(Key('card-$i')));
          final before = tester.getRect(find.byKey(Key('before-$i')));
          final after = tester.getRect(find.byKey(Key('after-$i')));
          expect(before.center.dx, lessThan(card.left));
          expect(after.center.dx, greaterThan(card.right));
          await tester.tap(find.byKey(Key('before-$i')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(Key('card-$i')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(Key('after-$i')));
          await tester.pumpAndSettle();
        }
        expect(taps, [
          for (var i = 0; i < n; i++) ...[i, i + 1],
        ]);
        expect(find.text('Antes'), findsNothing);
      },
    );
  }

  testWidgets('elegir flecha emite una sola vez aunque se toque repetido', (
    tester,
  ) async {
    final taps = await _pump(tester, [1990, 2000]);
    await tester.tap(find.byKey(const Key('card-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('after-0')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('after-0')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps, [1]);
  });

  testWidgets('abrir otra tarjeta cierra la anterior; tocar de nuevo cierra', (
    tester,
  ) async {
    await _pump(tester, [1990, 2000]);
    await tester.tap(find.byKey(const Key('card-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('card-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('before-0')), findsNothing);
    expect(find.byKey(const Key('before-1')), findsOneWidget);
    expect(find.text('Antes'), findsOneWidget);
    await tester.tap(find.byKey(const Key('card-1')));
    await tester.pumpAndSettle();
    expect(find.text('Antes'), findsNothing);
  });

  testWidgets('línea vacía: un único botón Colocar aquí (hueco 0)', (
    tester,
  ) async {
    final taps = await _pump(tester, []);
    expect(find.text('Colocar aquí'), findsOneWidget);
    await tester.tap(find.text('Colocar aquí'));
    expect(taps, [0]);
  });

  testWidgets(
    'no interactivo: sin botones ni flechas; marca el hueco elegido',
    (tester) async {
      final taps = await _pump(
        tester,
        [1998, 2012],
        interactive: false,
        selected: 1,
      );
      await tester.tap(find.byKey(const Key('card-0')));
      await tester.pump();
      expect(find.text('Colocar aquí'), findsNothing);
      expect(find.text('Antes'), findsNothing);
      expect(find.text('Elegido: Entre 1998 y 2012'), findsOneWidget);
      expect(taps, isEmpty);
    },
  );

  for (final width in [320.0, 360.0, 1000.0]) {
    testWidgets(
      '12 cartas a ${width.toInt()} px: fluye en filas sin desbordes',
      (tester) async {
        final years = [for (var i = 0; i < 12; i++) 1960 + i * 5];
        await _pump(tester, years, width: width);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('card-5')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final tops = {
          for (var i = 0; i < 12; i++)
            tester.getTopLeft(find.byKey(Key('card-$i'))).dy.round(),
        };
        if (width < 400) {
          expect(tops.length, greaterThan(1)); // varias filas
        } else {
          expect(
            tops.length,
            lessThanOrEqualTo(2),
          ); // pantalla ancha: pocas filas
        }
        for (var i = 0; i < 12; i++) {
          final r = tester.getRect(find.byKey(Key('card-$i')));
          expect(r.left, greaterThanOrEqualTo(0));
          expect(r.right, lessThanOrEqualTo(width));
        }
      },
    );
  }

  testWidgets('carta nueva hace stamp y la línea termina en reposo', (
    tester,
  ) async {
    Widget build(List<int> years) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TimelineView(cards: _cards(years), interactive: false),
        ),
      ),
    );
    await tester.pumpWidget(build([1990, 2000]));
    await tester.pumpAndSettle();
    await tester.pumpWidget(build([1990, 2000, 2010]));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('2010'), findsOneWidget);
  });
}
