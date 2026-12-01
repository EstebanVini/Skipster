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
  const cases = <(List<int>, List<String>)>[
    ([1998], ['Antes de 1998', 'Después de 1998']),
    ([1998, 2012], ['Antes de 1998', 'Entre 1998 y 2012', 'Después de 2012']),
    (
      [1970, 1985, 1998, 2012, 2020],
      [
        'Antes de 1970',
        'Entre 1970 y 1985',
        'Entre 1985 y 1998',
        'Entre 1998 y 2012',
        'Entre 2012 y 2020',
        'Después de 2020',
      ],
    ),
  ];

  for (final (years, labels) in cases) {
    testWidgets('${years.length} cartas: etiquetas e índice emitido', (
      tester,
    ) async {
      final taps = await _pump(tester, years);
      for (final l in labels) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
      expect(find.text('+ Colocar aquí'), findsNWidgets(labels.length));
      for (var i = 0; i < labels.length; i++) {
        await tester.tap(find.byKey(Key('slot-$i')));
      }
      expect(taps, List.generate(labels.length, (i) => i));
      // Tocar el texto de la etiqueta también emite su índice.
      taps.clear();
      await tester.tap(find.text(labels.last));
      expect(taps, [labels.length - 1]);
    });
  }

  testWidgets('sin cartas hay un solo hueco', (tester) async {
    final taps = await _pump(tester, []);
    await tester.tap(find.text('Primera carta'));
    expect(taps, [0]);
  });

  testWidgets('no interactivo: sin botones; marca el hueco elegido', (
    tester,
  ) async {
    final taps = await _pump(
      tester,
      [1998, 2012],
      interactive: false,
      selected: 1,
    );
    expect(find.text('+ Colocar aquí'), findsNothing);
    expect(find.text('Elegido: Entre 1998 y 2012'), findsOneWidget);
    expect(taps, isEmpty);
  });

  testWidgets('ancho: la línea es horizontal; angosto: vertical', (
    tester,
  ) async {
    await _pump(tester, [1998, 2012], width: 1000);
    expect(find.byType(TimelineView), findsOneWidget);
    final wide =
        tester.getTopLeft(find.byKey(const Key('slot-0'))).dy ==
        tester.getTopLeft(find.byKey(const Key('slot-2'))).dy;
    expect(wide, isTrue);

    await _pump(tester, [1998, 2012], width: 400);
    final narrow =
        tester.getTopLeft(find.byKey(const Key('slot-2'))).dy >
        tester.getTopLeft(find.byKey(const Key('slot-0'))).dy;
    expect(narrow, isTrue);
  });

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
