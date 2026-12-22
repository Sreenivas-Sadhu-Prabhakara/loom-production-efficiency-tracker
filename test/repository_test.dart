import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomtrack/data/shed_repository.dart';
import 'package:loomtrack/data/shed_store.dart';
import 'package:loomtrack/domain/model.dart';
import 'package:loomtrack/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final damaged in ['{"version":1,"looms":[{"id"', '"text"']) {
    testWidgets('an unreadable record is reported and kept: $damaged', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        ShedRepository.storageKey: damaged,
      });
      final prefs = await SharedPreferences.getInstance();
      final store = ShedStore(ShedRepository(prefs));
      await tester.pumpWidget(LoomTrackApp(store: store));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be read'), findsOneWidget);

      await store.update((s) => s.withWeaver(Weaver(id: 'w', name: 'Asha')));
      expect(prefs.getString(ShedRepository.storageKey), contains('Asha'));
      expect(prefs.getString(ShedRepository.damagedKey), damaged);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('a good record and a first start report nothing', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = ShedRepository(prefs);
    expect(first.load().weavers, isEmpty);
    expect(first.readFailed, isFalse);
    await first.save(Shed.empty.withWeaver(Weaver(id: 'w', name: 'Asha')));
    final again = ShedRepository(prefs);
    expect(again.load().weavers.single.name, 'Asha');
    expect(again.readFailed, isFalse);
    expect(prefs.getString(ShedRepository.damagedKey), isNull);
  });
}
