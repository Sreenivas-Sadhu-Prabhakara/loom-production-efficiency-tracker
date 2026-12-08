import 'package:flutter_test/flutter_test.dart';
import 'package:loomtrack/domain/efficiency.dart';
import 'package:loomtrack/domain/model.dart';
import 'package:loomtrack/domain/export.dart';

import 'fixtures.dart';

void main() {
  test('the production register has one row per log', () {
    final s = workedExample().withSettings(
      Settings(shedName: 'Shed, Somanur', udyamNumber: 'UDYAM-TN-33-0000001'),
    );
    final lines = entriesCsv(s).split('\n');
    expect(lines[0], 'shed,"Shed, Somanur"');
    expect(lines[1], 'udyam,UDYAM-TN-33-0000001');
    expect(lines[2], startsWith('date,shift,loom'));
    expect(
      lines[3],
      '2026-12-08,Day,Loom 7,Ramesh,B-101,60s cotton sheeting,180,720,120,600,'
      '97200,counter,41.15,from picks,75.0,'
      'Warp breaks 45; Power cut 60; Weft breaks 15',
    );
  });

  test('cells that look like formulas are defused', () {
    final s = workedExample().withWeaver(
      Weaver(id: 'w1', name: '=HYPERLINK()'),
    );
    expect(entriesCsv(s), contains("'=HYPERLINK()"));
  });

  test('the report lists looms, a total, then the Pareto', () {
    final s = workedExample();
    final csv = reportCsv(s, const Query(from: '2026-12-01', to: '2026-12-08'));
    expect(
      csv,
      contains('Loom 7,1,720,120,97200,129600,75.0,83.3,90.0,60,41.15'),
    );
    expect(csv, contains('ALL,1,720,120'));
    expect(csv, contains('Power cut,60,33.3,33.3,1'));
    expect(csv, contains('Unlogged stops / slow running,60,33.3,66.7,'));
  });
}
