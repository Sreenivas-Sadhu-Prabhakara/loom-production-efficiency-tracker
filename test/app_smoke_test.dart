import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomtrack/data/shed_repository.dart';
import 'package:loomtrack/data/shed_store.dart';
import 'package:loomtrack/domain/model.dart';
import 'package:loomtrack/main.dart';

/// The real widget tree over a record held in memory, with a fixed "today".
/// `ShedRepository.unavailable()` keeps it off the storage plugin; the
/// store, screens and arithmetic are the real ones.
Future<ShedStore> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = ShedStore(
    ShedRepository.unavailable(),
    clock: () => DateTime(2026, 12, 8, 18),
  );
  await tester.pumpWidget(LoomTrackApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> fillDialog(WidgetTester tester, List<String> values) async {
  final fields = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(TextField),
  );
  for (var i = 0; i < values.length; i++) {
    await tester.enterText(fields.at(i), values[i]);
  }
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an empty shed invites the first loom', (tester) async {
    await pumpApp(tester);
    expect(find.text('No looms yet'), findsOneWidget);
    expect(find.textContaining('gave the app no storage'), findsOneWidget);
  });

  testWidgets('setup, a logged shift, and the report', (tester) async {
    final store = await pumpApp(tester);

    // Setup: a loom (with one bad try), a weaver, a beam.
    await tester.tap(find.text('Add your first loom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add your first loom'));
    await tester.pumpAndSettle();
    await fillDialog(tester, ['Loom 7', 'fast']);
    expect(find.textContaining('Speed must be'), findsOneWidget);
    await fillDialog(tester, ['Loom 7', '180']);
    expect(store.shed.looms.single.ratedPpm, 180);

    await tester.tap(find.text('Add weaver'));
    await tester.pumpAndSettle();
    await fillDialog(tester, ['Ramesh']);

    await tester.tap(find.text('Gait a new beam'));
    await tester.pumpAndSettle();
    await fillDialog(tester, ['B-101', '60s sheeting', '1000', '60']);
    expect(store.shed.beams.single.lengthCm, 100000);

    // Log: the worked example.
    await tester.tap(find.text('Log'));
    await tester.pumpAndSettle();
    expect(find.text('Tue 8 Dec 2026'), findsOneWidget);
    await tester.tap(find.text('Log shift'));
    await tester.pumpAndSettle();
    expect(find.text('Log production'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Picks (counter)'),
      '97,200',
    );
    final idle = find.widgetWithText(TextField, 'min');
    await tester.enterText(idle.at(0), '45'); // warp breaks
    await tester.enterText(idle.at(1), '15'); // weft breaks
    await tester.enterText(idle.at(8), '60'); // power cut
    await tester.pumpAndSettle();
    expect(find.text('75.0%'), findsOneWidget);
    expect(find.text('83.3%'), findsOneWidget);
    expect(find.text('41.15 m'), findsOneWidget);
    await tester.tap(find.text('Save log'));
    await tester.pumpAndSettle();

    final e = store.shed.entries.single;
    expect(e.picks, 97200);
    expect(e.downMin, 120);
    expect(e.beamId, store.shed.beams.single.id);
    expect(e.weaverId, isNull);
    expect(find.text('Day · 75.0%'), findsOneWidget);

    // A second log for the same shift is refused, with the reason shown.
    await tester.tap(find.text('Log shift'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Day'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Picks (counter)'),
      '1000',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save log'));
    await tester.pumpAndSettle();
    expect(find.textContaining('already has a Day log'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.shed.entries, hasLength(1));

    // Report: efficiency, the Pareto, and the beam.
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    expect(find.text('75.0%'), findsWidgets);
    expect(
      find.textContaining('Power cut · 1 h · 1× on 1 loom(s)'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Unlogged stops / slow running · 1 h'),
      findsOneWidget,
    );
    expect(find.textContaining('41.15 m of 1000.00 m'), findsOneWidget);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('a saved 9 h limit is named and replaced in one tap, on a '
        'phone at text scale $scale', (tester) async {
      final store = await pumpApp(tester);
      tester.view.physicalSize = const Size(390, 844);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await store.update(
        (_) => Shed.fromJson({
          'settings': {'dailyLimitMin': 540, 'weeklyLimitMin': 2880},
        }),
      );
      await tester.pumpAndSettle();
      final notice = find.textContaining('out of date since 21 Nov 2025');
      expect(notice, findsOneWidget);
      await tester.tap(find.text('Setup'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(notice, 200);
      expect(store.shed.settings.dailyLimitMin, 540);

      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
      await tester.ensureVisible(find.text('Use 8 h a day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use 8 h a day'));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(store.shed.settings.dailyLimitMin, 480);
      expect(store.shed.settings.dailyLimitOn('2025-11-20'), 540);
    });
  }

  testWidgets('a kept 9 h is never shown as the law, and the notice says who '
      'the 8 h limit is for', (tester) async {
    final store = await pumpApp(tester);
    await store.update(
      (_) => Shed.fromJson({
        'settings': {'dailyLimitMin': 540, 'weeklyLimitMin': 2880},
      }),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('For sheds with 10 or more workers the limit'),
      findsOneWidget,
    );
    await tester.tap(find.text('Keep 9 h'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setup'));
    await tester.pumpAndSettle();
    final note = find.textContaining('The OSH Code limit is 8 h a day');
    await tester.scrollUntilVisible(note, 200);
    expect(note, findsOneWidget);

    await store.update(
      (s) => s.withSettings(s.settings.withLimits(dailyMin: 480)),
    );
    await tester.pumpAndSettle();
    expect(note, findsNothing);
  });
}
