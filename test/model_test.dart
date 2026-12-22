import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomtrack/domain/model.dart';

import 'fixtures.dart';

Matcher throwsMessage(String part) => throwsA(
  isA<ArgumentError>().having((e) => e.message, 'message', contains(part)),
);

void main() {
  group('validation', () {
    test('a loom needs a name and a sane speed', () {
      expect(
        () => Loom(id: 'a', name: ' ', ratedPpm: 100),
        throwsMessage('Loom name'),
      );
      expect(
        () => Loom(id: 'a', name: 'L', ratedPpm: 0),
        throwsMessage('Speed'),
      );
      expect(
        () => Loom(id: 'a', name: 'L', ratedPpm: maxPpm + 1),
        throwsMessage('Speed'),
      );
    });

    test('a beam needs a length and a PPI', () {
      expect(
        () => Beam(id: 'b', loomId: 'l', number: 'B', lengthCm: 0, ppi: 60),
        throwsMessage('length'),
      );
      expect(
        () => Beam(id: 'b', loomId: 'l', number: 'B', lengthCm: 10, ppi: 0),
        throwsMessage('Picks per inch'),
      );
    });

    test('a log needs picks or metres', () {
      expect(() => entry(id: 'x'), throwsMessage('pick count or the metres'));
    });

    test('idle time cannot be longer than the shift', () {
      expect(
        () => entry(
          id: 'x',
          scheduledMin: 60,
          picks: 1,
          stops: [Stop('power_cut', 61)],
        ),
        throwsMessage('longer than the shift'),
      );
    });

    test('a date must be real', () {
      expect(
        () => entry(id: 'x', day: '2026-02-30', picks: 1),
        throwsMessage('not a real date'),
      );
    });

    test('unknown idle reasons and zero minutes are refused', () {
      expect(() => Stop('nap', 5), throwsMessage('Unknown'));
      expect(() => Stop('power_cut', 0), throwsMessage('above 0'));
    });
  });

  group('the record', () {
    test('the same loom, day and shift cannot be logged twice', () {
      final s = workedExample();
      expect(
        () => s.withEntry(entry(id: 'dup', shift: ' day ', picks: 1)),
        throwsMessage('already has a'),
      );
      // Editing the existing log is fine.
      final edited = s.withEntry(entry(id: 'e1', picks: 90000));
      expect(edited.entries.single.picks, 90000);
    });

    test('a beam must be on the loom being logged', () {
      final s = workedExample().withLoom(
        Loom(id: 'l8', name: 'Loom 8', ratedPpm: 200),
      );
      expect(
        () =>
            s.withEntry(entry(id: 'x', loomId: 'l8', beamId: 'b101', picks: 1)),
        throwsMessage('different loom'),
      );
    });

    test('no new logs on a finished beam', () {
      final s = workedExample();
      final done = s.withBeam(s.beams.single.copyWith(finished: true));
      expect(
        () => done.withEntry(
          entry(id: 'x', shift: 'Night', beamId: 'b101', picks: 1),
        ),
        throwsMessage('already finished'),
      );
      // The log already on it can still be corrected.
      expect(
        done
            .withEntry(entry(id: 'e1', beamId: 'b101', picks: 5))
            .entries
            .single
            .picks,
        5,
      );
    });

    test('unknown loom or weaver is refused', () {
      final s = workedExample();
      expect(
        () => s.withEntry(entry(id: 'x', loomId: 'nope', picks: 1)),
        throwsMessage('Pick a loom'),
      );
      expect(
        () =>
            s.withEntry(entry(id: 'x', shift: 'N', weaverId: 'nope', picks: 1)),
        throwsMessage('weaver'),
      );
    });

    test('duplicate names are refused, case-insensitively', () {
      final s = workedExample();
      expect(
        () => s.withLoom(Loom(id: 'z', name: 'loom 7', ratedPpm: 1)),
        throwsMessage('already a loom'),
      );
      expect(
        () => s.withWeaver(Weaver(id: 'z', name: 'RAMESH')),
        throwsMessage('already a weaver'),
      );
      expect(
        () => s.withBeam(
          Beam(id: 'z', loomId: 'l7', number: 'b-101', lengthCm: 1, ppi: 1),
        ),
        throwsMessage('already used'),
      );
    });

    test('things with history cannot be deleted', () {
      final s = workedExample();
      expect(() => s.withoutLoom('l7'), throwsMessage('log entries'));
      expect(() => s.withoutWeaver('w1'), throwsMessage('log entries'));
      expect(() => s.withoutBeam('b101'), throwsMessage('log entries'));
      final empty = s.withoutEntry('e1');
      expect(empty.withoutLoom('l7').beams, isEmpty);
    });

    test('active beams are the unfinished ones on that loom', () {
      final s = workedExample().withBeam(
        Beam(id: 'b2', loomId: 'l7', number: 'B-102', lengthCm: 1, ppi: 1),
      );
      expect(s.activeBeams('l7').map((b) => b.number), ['B-102', 'B-101']);
    });
  });

  group('storage', () {
    test('round-trips through JSON unchanged', () {
      final s = workedExample().withSettings(
        Settings(
          shedName: 'Sri Lakshmi Looms',
          udyamNumber: 'UDYAM-TN-33-0000001',
        ),
      );
      final back = Shed.fromJson(jsonDecode(jsonEncode(s.toJson())));
      expect(jsonEncode(back.toJson()), jsonEncode(s.toJson()));
    });

    test('a bad row is dropped, not the whole record', () {
      final j = workedExample().toJson();
      (j['looms'] as List).add({'id': 'bad', 'name': '', 'ratedPpm': 10});
      (j['entries'] as List).add({'id': 'bad'});
      final back = Shed.fromJson(jsonDecode(jsonEncode(j)));
      expect(back.looms, hasLength(1));
      expect(back.entries, hasLength(1));
    });

    test('an entry with a bad stop is dropped whole', () {
      final j = workedExample().toJson();
      final e = Map<String, Object?>.from((j['entries'] as List).first as Map);
      e['id'] = 'e2';
      e['shift'] = 'Night';
      e['stops'] = [
        {'reason': 'nap', 'minutes': 5},
      ];
      (j['entries'] as List).add(e);
      expect(Shed.fromJson(jsonDecode(jsonEncode(j))).entries, hasLength(1));
    });

    test('garbage opens as an empty shed with default limits', () {
      final s = Shed.fromJson('nonsense');
      expect(s.looms, isEmpty);
      expect(s.settings.dailyLimitMin, 480);
      expect(s.settings.dailyLimitOutdated, isFalse);
      expect(s.settings.weeklyLimitMin, 2880);
    });
  });
}
