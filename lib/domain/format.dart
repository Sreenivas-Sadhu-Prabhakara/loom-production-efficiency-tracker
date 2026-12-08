/// Calendar days, parsing what people type, and writing figures back out.
///
/// Days are ISO strings (`2026-12-08`): they sort as text, carry no time zone
/// and no hour, which is exactly what a daily production register needs.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

String _two(int n) => n.toString().padLeft(2, '0');

/// `2026-12-08` for the calendar day [t] falls on, in its own time zone.
String isoDay(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';

final RegExp _isoDay = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The day back as a UTC midnight, or `null` if [s] is not a real date
/// (`2026-02-30` is rejected, not rolled into March).
DateTime? parseIsoDay(String s) {
  final m = _isoDay.firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final t = DateTime.utc(y, mo, d);
  if (t.year != y || t.month != mo || t.day != d) return null;
  return t;
}

bool isIsoDay(String s) => parseIsoDay(s) != null;

/// [day] moved by [n] calendar days. Done in UTC so a daylight-saving change
/// can never make a day 23 hours long and skip or repeat a date.
String addDays(String day, int n) =>
    isoDay(parseIsoDay(day)!.add(Duration(days: n)));

/// Every day from [from] to [to], both included, oldest first.
List<String> daysBetween(String from, String to) {
  final out = <String>[];
  for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) {
    out.add(d);
  }
  return out;
}

/// The Monday of the week [day] falls in. Weekly hour limits are counted per
/// Monday–Sunday week here; a shed whose week starts on another day should
/// read the weekly flag with that in mind.
String weekStart(String day) {
  final t = parseIsoDay(day)!;
  return isoDay(t.subtract(Duration(days: t.weekday - DateTime.monday)));
}

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `8 Dec`.
String shortDay(String day) {
  final t = parseIsoDay(day);
  if (t == null) return day;
  return '${t.day} ${_months[t.month - 1]}';
}

/// `Tue 8 Dec 2026`.
String longDay(String day) {
  final t = parseIsoDay(day);
  if (t == null) return day;
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${names[t.weekday - 1]} ${t.day} ${_months[t.month - 1]} ${t.year}';
}

/// A whole number as typed, with optional thousands separators (`1,20,000`
/// or `120 000`). `null` for anything else or anything above [max].
int? parseWhole(String input, {int max = 1000000000}) {
  final clean = input.trim().replaceAll(RegExp(r'[,\s]'), '');
  if (!RegExp(r'^\d{1,10}$').hasMatch(clean)) return null;
  final n = int.parse(clean);
  return n > max ? null : n;
}

/// Metres as typed (`42`, `42.5`, `42.75`) to whole centimetres, read digit
/// by digit so `0.1` m is exactly 10 cm. `null` for more than two decimals,
/// negatives or text.
int? parseMetresToCm(String input, {int maxCm = 100000000}) {
  final m = RegExp(r'^(\d{1,7})(?:[.,](\d{1,2}))?$').firstMatch(input.trim());
  if (m == null) return null;
  final cm =
      int.parse(m.group(1)!) * 100 +
      int.parse((m.group(2) ?? '').padRight(2, '0'));
  return cm > maxCm ? null : cm;
}

/// `1,234.50 m` style, without the grouping: `1234.50 m`.
String metres(int cm) {
  final sign = cm < 0 ? '-' : '';
  final a = cm.abs();
  return '$sign${a ~/ 100}.${_two(a % 100)} m';
}

/// The metre text [parseMetresToCm] reads back to the same value.
String metresText(int cm) {
  final frac = cm % 100;
  return frac == 0 ? '${cm ~/ 100}' : '${cm ~/ 100}.${_two(frac)}';
}

/// Indian digit grouping (`12,34,567`), as a shed owner reads a pick count.
String grouped(int n) {
  if (n < 0) return '-${grouped(-n)}';
  final s = n.toString();
  if (s.length <= 3) return s;
  final head = s.substring(0, s.length - 3);
  final tail = s.substring(s.length - 3);
  final parts = <String>[];
  for (var i = head.length; i > 0; i -= 2) {
    parts.insert(0, head.substring(i - 2 < 0 ? 0 : i - 2, i));
  }
  return '${parts.join(',')},$tail';
}

/// `7 h 30 min`, `45 min`.
String hoursMinutes(int minutes) {
  if (minutes < 0) return '-${hoursMinutes(-minutes)}';
  if (minutes < 60) return '$minutes min';
  final m = minutes % 60;
  return m == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h ${_two(m)} min';
}

/// `72.4%`, or `—` when the figure cannot be known.
String percent(double? ratio) {
  if (ratio == null || ratio.isNaN || ratio.isInfinite) return '—';
  final tenths = (ratio * 1000).round();
  final sign = tenths < 0 ? '-' : '';
  final a = tenths.abs();
  return '$sign${a ~/ 10}.${a % 10}%';
}

/// `+3.7 pts`, `-0.4 pts`, or `—`.
String pointsChange(double? from, double? to) {
  if (from == null || to == null) return '—';
  final tenths = ((to - from) * 1000).round();
  final sign = tenths > 0
      ? '+'
      : tenths < 0
      ? '-'
      : '±';
  final a = tenths.abs();
  return '$sign${a ~/ 10}.${a % 10} pts';
}

/// The Udyam Registration Number as printed on the certificate:
/// `UDYAM-XX-00-0000000` (state code, district code, serial). A soft check:
/// it says the text is shaped right, not that the number is registered.
bool looksLikeUdyam(String s) =>
    RegExp(r'^UDYAM-[A-Z]{2}-\d{2}-\d{7}$').hasMatch(s.trim().toUpperCase());

/// Hours as typed (`12`, `7.5`, `7:30`) to whole minutes, rounded to the
/// nearest minute. `null` for text, zero, or more than [maxMinutes].
int? parseHoursToMinutes(String input, {int maxMinutes = 24 * 60}) {
  final t = input.trim();
  int? minutes;
  final clock = RegExp(r'^(\d{1,2}):([0-5]\d)$').firstMatch(t);
  final dec = RegExp(r'^(\d{1,2})(?:[.,](\d{1,2}))?$').firstMatch(t);
  if (clock != null) {
    minutes = int.parse(clock.group(1)!) * 60 + int.parse(clock.group(2)!);
  } else if (dec != null) {
    final hundredths = int.parse((dec.group(2) ?? '').padRight(2, '0'));
    minutes = int.parse(dec.group(1)!) * 60 + (hundredths * 60 + 50) ~/ 100;
  }
  if (minutes == null || minutes <= 0 || minutes > maxMinutes) return null;
  return minutes;
}

/// Minutes back to the hour text [parseHoursToMinutes] reads: `12`, `7:30`.
String hoursText(int minutes) {
  final m = minutes % 60;
  return m == 0 ? '${minutes ~/ 60}' : '${minutes ~/ 60}:${_two(m)}';
}
