import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomtrack/domain/efficiency.dart';
import 'package:loomtrack/domain/model.dart';
import 'package:loomtrack/domain/reasons.dart';

import 'fixtures.dart';

void main() {
  group('picks and metres', () {
    test('metres from picks through PPI, 1 inch = 2.54 cm', () {
      // 97,200 picks / 60 PPI = 1,620 in = 4,114.8 cm.
      expect(cmFromPicks(97200, 60), 4115);
      expect(cmFromPicks(6000, 60), 254); // 100 in exactly
      expect(cmFromPicks(0, 60), 0);
    });

    test('picks from metres, rounded half up', () {
      expect(picksFromCm(254, 60), 6000);
      // 6 m at 50 PPI = 11,811.02 picks.
      expect(picksFromCm(600, 50), 11811);
    });

    test('a log with no count and no beam has unknown picks', () {
      final shed = workedExample();
      final e = entry(id: 'x', shift: 'Night', wovenCm: 3000);
      expect(picksOf(e, shed), isNull);
      expect(cmOf(e, shed), 3000);
    });
  });

  group('the worked example', () {
    late Shed shed;
    late Totals t;
    setUp(() {
      shed = workedExample();
      t = totalsOf(shed.entries, shed);
    });

    test('efficiency, utilisation and running efficiency', () {
      expect(t.capacityPicks, 129600); // 180 × 720
      expect(t.idleMin, 120);
      expect(t.runMin, 600);
      expect(t.efficiency, closeTo(0.75, 1e-12));
      expect(t.utilisation, closeTo(600 / 720, 1e-12));
      expect(t.runningEfficiency, closeTo(0.90, 1e-12));
      expect(
        t.utilisation! * t.runningEfficiency!,
        closeTo(t.efficiency!, 1e-12),
      );
    });

    test('unlogged loss closes the gap to full output', () {
      // 180 × 600 = 108,000 possible while running; 97,200 made.
      expect(t.unloggedMin, 60);
      final productive = t.picks ~/ 180; // 540 min
      expect(productive + t.idleMin + t.unloggedMin, 720);
    });

    test('metres from the counter and the beam PPI', () {
      expect(t.wovenCm, 4115);
      expect(t.unmeasuredLogs, 0);
    });

    test('Pareto: biggest first, ties by name, shares add to 100%', () {
      final rows = idlePareto(shed.entries, shed);
      expect(
        [for (final r in rows) r.label],
        [
          'Power cut',
          'Unlogged stops / slow running',
          'Warp breaks',
          'Weft breaks',
        ],
      );
      expect([for (final r in rows) r.minutes], [60, 60, 45, 15]);
      expect(rows[0].share, closeTo(1 / 3, 1e-12));
      expect(rows[2].cumulative, closeTo(165 / 180, 1e-12));
      expect(rows.last.cumulative, closeTo(1, 1e-12));
      expect(rows[0].stops, 1);
      expect(rows[0].looms, 1);
    });

    test('Pareto without the unlogged row', () {
      final rows = idlePareto(shed.entries, shed, includeUnlogged: false);
      expect(rows.map((r) => r.code), isNot(contains(unloggedCode)));
      expect(rows.first.share, closeTo(60 / 120, 1e-12));
    });

    test('idle time by who has to fix it', () {
      expect(idleByOwner(shed.entries), [(Owner.yarn, 60), (Owner.power, 60)]);
    });
  });

  group('aggregation', () {
    Shed twoLooms() {
      var s = workedExample().withLoom(
        Loom(id: 'l8', name: 'Loom 8', ratedPpm: 200),
      );
      s = s.withWeaver(Weaver(id: 'w2', name: 'Suresh'));
      // Loom 8: 720 min at 200 ppm = 144,000; made 129,600 = 90%.
      s = s.withEntry(
        entry(
          id: 'e2',
          loomId: 'l8',
          ratedPpm: 200,
          picks: 129600,
          weaverId: 'w2',
        ),
      );
      return s;
    }

    test('shed efficiency weights each loom by its capacity', () {
      final s = twoLooms();
      final t = totalsOf(s.entries, s);
      expect(
        t.efficiency,
        closeTo((97200 + 129600) / (129600 + 144000), 1e-12),
      );
    });

    test('per loom, lowest efficiency first', () {
      final s = twoLooms();
      final rows = byLoom(s.entries, s);
      expect(rows.map((r) => r.$1.name), ['Loom 7', 'Loom 8']);
      expect(rows[1].$2.efficiency, closeTo(0.9, 1e-12));
    });

    test('per weaver, highest efficiency first', () {
      final s = twoLooms();
      final rows = byWeaver(s.entries, s);
      expect(rows.map((r) => r.$1.name), ['Suresh', 'Ramesh']);
    });

    test('a log with no count is in utilisation but not in efficiency', () {
      var s = twoLooms();
      s = s.withEntry(
        entry(
          id: 'e3',
          shift: 'Night',
          wovenCm: 2000,
          stops: [Stop('no_weaver', 720)],
        ),
      );
      final t = totalsOf(s.entries, s);
      expect(t.logs, 3);
      expect(t.countedLogs, 2);
      expect(t.capacityPicks, 129600 + 144000);
      expect(t.idleMin, 120 + 720);
      expect(t.unmeasuredLogs, 1); // loom 8 has no beam and no measure
    });

    test('metres-only handloom log works back to picks via the beam', () {
      var s = Shed.empty
          .withLoom(Loom(id: 'h1', name: 'Pit loom 1', ratedPpm: 60))
          .withBeam(
            Beam(
              id: 'hb',
              loomId: 'h1',
              number: 'H-1',
              lengthCm: 3000,
              ppi: 50,
            ),
          );
      s = s.withEntry(
        entry(
          id: 'h',
          loomId: 'h1',
          ratedPpm: 60,
          scheduledMin: 480,
          beamId: 'hb',
          wovenCm: 600,
        ),
      );
      final t = totalsOf(s.entries, s);
      expect(t.picks, 11811);
      expect(t.efficiency, closeTo(11811 / 28800, 1e-12));
      expect(t.wovenCm, 600);
    });

    test('more picks than the loom could make is flagged, not counted '
        'as negative loss', () {
      var s = workedExample();
      s = s.withEntry(entry(id: 'o', shift: 'Night', picks: 130000));
      final t = totalsOf([s.entries.last], s);
      expect(t.overSpeedLogs, 1);
      expect(t.unloggedMin, 0);
      expect(t.efficiency! > 1, isTrue);
    });

    test('empty totals give no ratios', () {
      final t = Totals();
      expect(t.efficiency, isNull);
      expect(t.utilisation, isNull);
      expect(t.runningEfficiency, isNull);
    });
  });

  group('trend by day', () {
    test('every day of the range, empty days included', () {
      var s = workedExample();
      s = s.withEntry(entry(id: 'e0', day: '2026-12-06', picks: 64800));
      final q = const Query(from: '2026-12-05', to: '2026-12-08');
      final rows = byDay(s, q);
      expect(rows.map((r) => r.$1), [
        '2026-12-05',
        '2026-12-06',
        '2026-12-07',
        '2026-12-08',
      ]);
      expect(rows[0].$2.logs, 0);
      expect(rows[1].$2.efficiency, closeTo(0.5, 1e-12));
      expect(rows[3].$2.efficiency, closeTo(0.75, 1e-12));
    });

    test('previous window is the same length, just before', () {
      final q = const Query(from: '2026-12-02', to: '2026-12-08');
      final p = q.previous();
      expect(p.from, '2026-11-25');
      expect(p.to, '2026-12-01');
    });

    test('a query can be limited to one loom', () {
      var s = workedExample().withLoom(
        Loom(id: 'l8', name: 'Loom 8', ratedPpm: 200),
      );
      s = s.withEntry(entry(id: 'e2', loomId: 'l8', ratedPpm: 200, picks: 1));
      final q = const Query(from: '2026-12-08', to: '2026-12-08', loomId: 'l8');
      expect(q.of(s).map((e) => e.id), ['e2']);
    });
  });

  group('beam progress', () {
    test('woven, remaining and days left at the recent rate', () {
      var s = workedExample(); // 41.15 m on 8 Dec
      s = s.withEntry(
        entry(id: 'n', shift: 'Night', beamId: 'b101', wovenCm: 3885),
      );
      s = s.withEntry(
        entry(id: 'd9', day: '2026-12-09', beamId: 'b101', wovenCm: 6000),
      );
      final p = beamProgress(s).single;
      expect(p.wovenCm, 4115 + 3885 + 6000);
      expect(p.remainingCm, 100000 - 14000);
      expect(p.cmPerDay, 7000); // (8000 + 6000) / 2 days
      expect(p.daysLeft, 13); // 86,000 / 7,000 = 12.3 → 13
      expect(p.done, closeTo(0.14, 1e-12));
    });

    test('the rate uses only the most recent days', () {
      var s = workedExample();
      for (var d = 1; d <= 9; d++) {
        s = s.withEntry(
          entry(
            id: 'r$d',
            day: '2026-11-0$d',
            beamId: 'b101',
            wovenCm: d <= 2 ? 100 : 1000,
          ),
        );
      }
      final p = beamProgress(s, rateDays: 3).single;
      // Last 3 days with output: 8 Nov, 9 Nov and 8 Dec (1000+1000+4115).
      expect(p.cmPerDay, (1000 + 1000 + 4115) ~/ 3);
    });

    test('a full beam has zero days left; no output has no estimate', () {
      var s = Shed.empty
          .withLoom(Loom(id: 'l', name: 'L', ratedPpm: 100))
          .withBeam(
            Beam(id: 'a', loomId: 'l', number: 'A', lengthCm: 500, ppi: 40),
          )
          .withBeam(
            Beam(id: 'b', loomId: 'l', number: 'B', lengthCm: 500, ppi: 40),
          );
      s = s.withEntry(
        entry(id: 'x', loomId: 'l', ratedPpm: 100, beamId: 'a', wovenCm: 600),
      );
      final ps = beamProgress(s);
      expect(ps[0].daysLeft, 0);
      expect(ps[1].daysLeft, isNull);
    });

    test('finished beams sort last', () {
      var s = workedExample().withBeam(
        Beam(
          id: 'a0',
          loomId: 'l7',
          number: 'A-0',
          lengthCm: 100,
          ppi: 60,
          finished: true,
        ),
      );
      expect(beamProgress(s).map((p) => p.beam.number), ['B-101', 'A-0']);
    });
  });

  group('weaver hours', () {
    Shed shedWithLimits() => workedExample()
        .withLoom(Loom(id: 'l8', name: 'Loom 8', ratedPpm: 200))
        .withLoom(Loom(id: 'l9', name: 'Loom 9', ratedPpm: 200));

    test('one weaver on several looms in one shift counts the shift once', () {
      var s = shedWithLimits();
      s = s.withEntry(
        entry(
          id: 'a',
          loomId: 'l8',
          ratedPpm: 200,
          scheduledMin: 480,
          weaverId: 'w1',
          picks: 1,
        ),
      );
      s = s.withEntry(
        entry(
          id: 'b',
          loomId: 'l9',
          ratedPpm: 200,
          scheduledMin: 480,
          weaverId: 'w1',
          picks: 1,
        ),
      );
      expect(weaverDayMinutes(s)['w1']!['2026-12-08'], 720);
    });

    test('a 12-hour shift is over the default 8-hour daily limit', () {
      final s = workedExample();
      final flags = hoursFlags(
        s,
        const Query(from: '2026-12-08', to: '2026-12-08'),
      );
      expect(flags, hasLength(1));
      expect(flags.single.weekly, isFalse);
      expect(flags.single.minutes, 720);
      expect(flags.single.limit, 480);
    });

    // One weaver, one shift of [minutes] on [day].
    Shed shift(String day, int minutes) => shedWithLimits()
        .withoutEntry('e1')
        .withEntry(
          entry(
            id: 'x',
            day: day,
            scheduledMin: minutes,
            weaverId: 'w1',
            picks: 1,
          ),
        );
    List<HoursFlag> flagsOn(Shed s, String day) =>
        hoursFlags(s, Query(from: day, to: day));

    test('9 h is the limit up to 20 Nov 2025, 8 h from 21 Nov 2025', () {
      expect(flagsOn(shift('2025-11-20', 540), '2025-11-20'), isEmpty);
      expect(flagsOn(shift('2025-11-20', 541), '2025-11-20').single.limit, 540);
      expect(flagsOn(shift('2025-11-21', 480), '2025-11-21'), isEmpty);
      expect(flagsOn(shift('2025-11-21', 481), '2025-11-21').single.limit, 480);
    });

    test('a saved 9 h limit is kept and reported until the owner acts', () {
      // As the version before 22 Dec 2026 wrote it: one daily limit.
      final json = shift('2026-12-08', 510).toJson();
      json['settings'] = {
        'shedName': 'Shed',
        'udyamNumber': '',
        'dailyLimitMin': 540,
        'weeklyLimitMin': 2880,
      };
      Shed reopen(Shed s) => Shed.fromJson(jsonDecode(jsonEncode(s.toJson())));
      var s = reopen(
        Shed.fromJson(json).withWeaver(Weaver(id: 'n', name: 'N')),
      );
      expect(s.settings.dailyLimitOutdated, isTrue);
      expect(flagsOn(s, '2026-12-08'), isEmpty);

      final kept = reopen(s.withSettings(s.settings.withLimits(dailyMin: 540)));
      expect(kept.settings.dailyLimitOutdated, isFalse);
      expect(flagsOn(kept, '2026-12-08'), isEmpty);

      s = reopen(s.withSettings(s.settings.withLimits(dailyMin: 480)));
      expect(s.settings.dailyLimitOutdated, isFalse);
      expect(s.settings.shedName, 'Shed');
      expect(flagsOn(s, '2026-12-08').single.limit, 480);
      expect(s.settings.dailyLimitOn('2025-11-20'), 540);
    });

    test('an owner\'s own old limit is kept for old days', () {
      final s = Settings.fromJson({'dailyLimitMin': 600});
      expect(s.dailyLimitOutdated, isTrue);
      expect(s.withLimits(dailyMin: 480).dailyLimitOn('2025-11-20'), 600);
      final low = Settings.fromJson({'dailyLimitMin': 450});
      expect(low.dailyLimitOutdated, isFalse);
      expect(low.dailyLimitOn('2025-11-20'), 450);
    });

    test('limits are the shed\'s own setting', () {
      final s = workedExample().withSettings(
        Settings(dailyLimitMin: 720, weeklyLimitMin: 72 * 60),
      );
      expect(
        hoursFlags(s, const Query(from: '2026-12-01', to: '2026-12-31')),
        isEmpty,
      );
    });

    test('weekly flag adds both shifts of every day of the week', () {
      var s = workedExample().withSettings(Settings(dailyLimitMin: 1440));
      // Mon 7 Dec 2026 .. Sun 13 Dec 2026, 8 h a day = 56 h > 48 h.
      for (var d = 7; d <= 13; d++) {
        final day = '2026-12-${d.toString().padLeft(2, '0')}';
        s = s.withEntry(
          entry(
            id: 'w$d',
            day: day,
            shift: 'Night',
            scheduledMin: 480,
            weaverId: 'w1',
            picks: 1,
          ),
        );
      }
      final flags = hoursFlags(
        s,
        const Query(from: '2026-12-10', to: '2026-12-10'),
      );
      expect(flags.single.weekly, isTrue);
      expect(flags.single.period, '2026-12-07');
      expect(flags.single.minutes, 7 * 480 + 720);
    });
  });
}
