import 'package:flutter_test/flutter_test.dart';
import 'package:loomtrack/domain/format.dart';

void main() {
  test('ISO days: real dates only, no roll-over', () {
    expect(isIsoDay('2026-12-08'), isTrue);
    expect(isIsoDay('2026-02-29'), isFalse);
    expect(isIsoDay('2028-02-29'), isTrue);
    expect(isIsoDay('8/12/2026'), isFalse);
  });

  test('adding days crosses months and years', () {
    expect(addDays('2026-12-31', 1), '2027-01-01');
    expect(addDays('2026-03-01', -1), '2026-02-28');
    expect(daysBetween('2026-12-30', '2027-01-02'), hasLength(4));
    expect(daysBetween('2026-12-02', '2026-12-01'), isEmpty);
  });

  test('weeks start on Monday', () {
    expect(weekStart('2026-12-07'), '2026-12-07'); // Monday
    expect(weekStart('2026-12-13'), '2026-12-07'); // Sunday
    expect(weekStart('2027-01-01'), '2026-12-28');
  });

  test('metres parse exactly to centimetres', () {
    expect(parseMetresToCm('42'), 4200);
    expect(parseMetresToCm('42.5'), 4250);
    expect(parseMetresToCm('0,1'), 10);
    expect(parseMetresToCm('1.234'), isNull);
    expect(parseMetresToCm('-3'), isNull);
    expect(parseMetresToCm('abc'), isNull);
    expect(metres(4115), '41.15 m');
    expect(metresText(4200), '42');
    expect(metresText(4205), '42.05');
  });

  test('whole numbers accept grouping', () {
    expect(parseWhole('97,200'), 97200);
    expect(parseWhole('1,20,000'), 120000);
    expect(parseWhole('12.5'), isNull);
    expect(parseWhole('5', max: 4), isNull);
  });

  test('Indian grouping and durations', () {
    expect(grouped(97200), '97,200');
    expect(grouped(1234567), '12,34,567');
    expect(grouped(999), '999');
    expect(hoursMinutes(720), '12 h');
    expect(hoursMinutes(45), '45 min');
    expect(hoursMinutes(125), '2 h 05 min');
  });

  test('percent and point changes', () {
    expect(percent(0.75), '75.0%');
    expect(percent(600 / 720), '83.3%');
    expect(percent(null), '—');
    expect(pointsChange(0.684, 0.721), '+3.7 pts');
    expect(pointsChange(0.7, 0.7), '±0.0 pts');
    expect(pointsChange(null, 0.7), '—');
  });

  test('Udyam number shape', () {
    expect(looksLikeUdyam('UDYAM-TN-33-0012345'), isTrue);
    expect(looksLikeUdyam('udyam-tn-33-0012345'), isTrue);
    expect(looksLikeUdyam('UDYAM-TN-3-0012345'), isFalse);
    expect(looksLikeUdyam('UAM123'), isFalse);
  });

  test('hours parse to whole minutes', () {
    expect(parseHoursToMinutes('12'), 720);
    expect(parseHoursToMinutes('7.5'), 450);
    expect(parseHoursToMinutes('7:30'), 450);
    expect(parseHoursToMinutes('7.33'), 440);
    expect(parseHoursToMinutes('0'), isNull);
    expect(parseHoursToMinutes('25'), isNull);
    expect(parseHoursToMinutes('7:75'), isNull);
    expect(hoursText(720), '12');
    expect(hoursText(450), '7:30');
  });
}
