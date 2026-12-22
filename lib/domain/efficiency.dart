/// Loom efficiency, idle causes, output trends, beam progress and weaver
/// hours, worked out from the daily log.
///
/// The weaving definitions used throughout:
///
///   capacity picks      = rated picks per minute × scheduled minutes
///   loom efficiency     = actual picks ÷ capacity picks
///   utilisation         = (scheduled − idle minutes) ÷ scheduled
///   running efficiency  = actual picks ÷ (rated ppm × running minutes)
///   unlogged loss (min) = (rated ppm × running minutes − actual picks) ÷ ppm
///
/// so loom efficiency = utilisation × running efficiency for any one log,
/// and every scheduled minute is either productive, logged idle time, or
/// unlogged loss (short stops nobody wrote down, or running below speed).
///
/// Picks and metres convert through the picks per inch of the beam's sort:
/// metres = picks ÷ PPI × 2.54 cm. All sums are integers; a ratio is only
/// formed at the end, for display.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'format.dart';
import 'model.dart';
import 'reasons.dart';

/// Cloth woven by [picks] at [ppi] picks per inch, in whole centimetres,
/// rounded half up. 1 inch = 2.54 cm exactly.
int cmFromPicks(int picks, int ppi) => (picks * 254 + ppi * 50) ~/ (ppi * 100);

/// Picks needed to weave [cm] at [ppi], rounded half up.
int picksFromCm(int cm, int ppi) => (cm * ppi * 100 + 127) ~/ 254;

/// The pick count of a log: as counted, or worked back from measured metres
/// and the beam's PPI. `null` when neither is possible (metres only and no
/// beam chosen), and then the log is left out of efficiency.
int? picksOf(Entry e, Shed shed) {
  if (e.picks != null) return e.picks;
  final beam = shed.beamById(e.beamId);
  if (beam == null || e.wovenCm == null) return null;
  return picksFromCm(e.wovenCm!, beam.ppi);
}

/// Cloth woven in a log: as measured, or worked out from picks and the
/// beam's PPI. `null` when neither is possible.
int? cmOf(Entry e, Shed shed) {
  if (e.wovenCm != null) return e.wovenCm;
  final beam = shed.beamById(e.beamId);
  if (beam == null || e.picks == null) return null;
  return cmFromPicks(e.picks!, beam.ppi);
}

/// Running sums over any set of logs. Add logs with [add]; read the ratios.
class Totals {
  int logs = 0;
  int scheduledMin = 0;
  int idleMin = 0;

  /// Logs whose pick count is known (counted or worked back from metres).
  int countedLogs = 0;
  int picks = 0;
  int capacityPicks = 0;
  int runCapacityPicks = 0;

  /// Unlogged loss, summed per log in whole minutes.
  int unloggedMin = 0;

  /// Logs with more picks than the loom could make while running: the rated
  /// speed or the count is wrong. Their unlogged loss is taken as zero.
  int overSpeedLogs = 0;

  int wovenCm = 0;

  /// Logs with no metre figure at all (no beam picked and no measure).
  int unmeasuredLogs = 0;

  final Set<String> days = {};

  void add(Entry e, Shed shed) {
    logs++;
    days.add(e.day);
    scheduledMin += e.scheduledMin;
    idleMin += e.downMin;
    final p = picksOf(e, shed);
    if (p != null) {
      countedLogs++;
      picks += p;
      capacityPicks += e.ratedPpm * e.scheduledMin;
      final runCap = e.ratedPpm * e.runMin;
      runCapacityPicks += runCap;
      if (p > runCap) {
        overSpeedLogs++;
      } else {
        unloggedMin += (runCap - p + e.ratedPpm ~/ 2) ~/ e.ratedPpm;
      }
    }
    final cm = cmOf(e, shed);
    if (cm == null) {
      unmeasuredLogs++;
    } else {
      wovenCm += cm;
    }
  }

  int get runMin => scheduledMin - idleMin;

  static double? _ratio(int a, int b) => b == 0 ? null : a / b;

  /// Over counted logs only: a log with no count is left out rather than
  /// dragging efficiency to zero.
  double? get efficiency => _ratio(picks, capacityPicks);

  /// Over every log: idle minutes are known even without a count.
  double? get utilisation => _ratio(runMin, scheduledMin);

  double? get runningEfficiency => _ratio(picks, runCapacityPicks);
}

Totals totalsOf(Iterable<Entry> entries, Shed shed) {
  final t = Totals();
  for (final e in entries) {
    t.add(e, shed);
  }
  return t;
}

/// Which logs a report covers: a day range, both ends included, and
/// optionally one loom.
class Query {
  const Query({required this.from, required this.to, this.loomId});

  final String from;
  final String to;
  final String? loomId;

  bool covers(Entry e) =>
      e.day.compareTo(from) >= 0 &&
      e.day.compareTo(to) <= 0 &&
      (loomId == null || e.loomId == loomId);

  List<Entry> of(Shed shed) => [
    for (final e in shed.entries)
      if (covers(e)) e,
  ];

  /// The same number of days immediately before this range.
  Query previous() {
    final span = daysBetween(from, to).length;
    return Query(
      from: addDays(from, -span),
      to: addDays(from, -1),
      loomId: loomId,
    );
  }
}

/// One row of the idle-cause Pareto.
class ParetoRow {
  ParetoRow({
    required this.code,
    required this.label,
    required this.minutes,
    required this.stops,
    required this.looms,
  });

  /// A reason code, or [unloggedCode] for the loss nobody wrote down.
  final String code;
  final String label;
  final int minutes;

  /// Times the reason was logged (0 for the unlogged row).
  final int stops;

  /// Distinct looms it hit (0 for the unlogged row).
  final int looms;

  double share = 0;
  double cumulative = 0;
}

const String unloggedCode = '_unlogged';

/// Idle minutes per reason, biggest first, with share of all lost time and
/// a running total. With [includeUnlogged], the loss between what the
/// counter shows and what the loom could have made while running is its own
/// row, so the lost time adds up to the whole gap.
List<ParetoRow> idlePareto(
  Iterable<Entry> entries,
  Shed shed, {
  bool includeUnlogged = true,
}) {
  final minutes = <String, int>{};
  final stops = <String, int>{};
  final looms = <String, Set<String>>{};
  for (final e in entries) {
    for (final s in e.stops) {
      minutes[s.reasonCode] = (minutes[s.reasonCode] ?? 0) + s.minutes;
      stops[s.reasonCode] = (stops[s.reasonCode] ?? 0) + 1;
      (looms[s.reasonCode] ??= {}).add(e.loomId);
    }
  }
  final rows = [
    for (final code in minutes.keys)
      ParetoRow(
        code: code,
        label: reasonFor(code).label,
        minutes: minutes[code]!,
        stops: stops[code]!,
        looms: looms[code]!.length,
      ),
  ];
  if (includeUnlogged) {
    final unlogged = totalsOf(entries, shed).unloggedMin;
    if (unlogged > 0) {
      rows.add(
        ParetoRow(
          code: unloggedCode,
          label: 'Unlogged stops / slow running',
          minutes: unlogged,
          stops: 0,
          looms: 0,
        ),
      );
    }
  }
  rows.sort((a, b) {
    final c = b.minutes.compareTo(a.minutes);
    return c != 0 ? c : a.label.compareTo(b.label);
  });
  final total = rows.fold(0, (s, r) => s + r.minutes);
  var running = 0;
  for (final r in rows) {
    running += r.minutes;
    r.share = total == 0 ? 0 : r.minutes / total;
    r.cumulative = total == 0 ? 0 : running / total;
  }
  return rows;
}

/// Idle minutes per [Owner], biggest first: who has to fix most of it.
List<(Owner, int)> idleByOwner(Iterable<Entry> entries) {
  final m = <Owner, int>{};
  for (final e in entries) {
    for (final s in e.stops) {
      final o = reasonFor(s.reasonCode).owner;
      m[o] = (m[o] ?? 0) + s.minutes;
    }
  }
  return m.entries.map((x) => (x.key, x.value)).toList()..sort((a, b) {
    final c = b.$2.compareTo(a.$2);
    return c != 0 ? c : a.$1.index.compareTo(b.$1.index);
  });
}

/// Totals per loom for the logs in [entries], lowest efficiency first, so
/// the loom that needs attention is the first row. Looms with no counted log
/// go last.
List<(Loom, Totals)> byLoom(Iterable<Entry> entries, Shed shed) {
  final m = <String, Totals>{};
  for (final e in entries) {
    (m[e.loomId] ??= Totals()).add(e, shed);
  }
  final rows = [
    for (final l in shed.looms)
      if (m[l.id] != null) (l, m[l.id]!),
  ];
  rows.sort((a, b) => _byEfficiency(a.$2, b.$2, a.$1.name, b.$1.name));
  return rows;
}

/// Totals per weaver, highest efficiency first. Logs with no weaver set are
/// left out.
List<(Weaver, Totals)> byWeaver(Iterable<Entry> entries, Shed shed) {
  final m = <String, Totals>{};
  for (final e in entries) {
    final w = e.weaverId;
    if (w != null) (m[w] ??= Totals()).add(e, shed);
  }
  final rows = [
    for (final w in shed.weavers)
      if (m[w.id] != null) (w, m[w.id]!),
  ];
  rows.sort((a, b) => _byEfficiency(b.$2, a.$2, a.$1.name, b.$1.name));
  return rows;
}

int _byEfficiency(Totals a, Totals b, String an, String bn) {
  final ea = a.efficiency, eb = b.efficiency;
  if (ea == null && eb == null) return an.compareTo(bn);
  if (ea == null) return 1;
  if (eb == null) return -1;
  final c = ea.compareTo(eb);
  return c != 0 ? c : an.compareTo(bn);
}

/// One [Totals] per calendar day of the query, oldest first, empty days
/// included so a gap in the log shows as a gap.
List<(String, Totals)> byDay(Shed shed, Query q) {
  final m = <String, Totals>{};
  for (final e in q.of(shed)) {
    (m[e.day] ??= Totals()).add(e, shed);
  }
  return [for (final d in daysBetween(q.from, q.to)) (d, m[d] ?? Totals())];
}

/// How far a beam has got.
class BeamProgress {
  BeamProgress(this.beam);

  final Beam beam;
  int wovenCm = 0;
  int logs = 0;

  /// Logs on this beam with no metres known.
  int unmeasuredLogs = 0;

  /// Cloth per day over the recent days that had output on this beam.
  int? cmPerDay;

  int get remainingCm => beam.lengthCm - wovenCm;

  double get done => wovenCm / beam.lengthCm;

  /// Whole days left at the recent rate, rounded up. `null` with no rate, 0
  /// when the woven length already reaches the beam length.
  int? get daysLeft {
    if (remainingCm <= 0) return 0;
    final r = cmPerDay;
    if (r == null || r <= 0) return null;
    return (remainingCm + r - 1) ~/ r;
  }
}

/// Progress of every beam, unfinished ones first. The daily rate is cloth
/// per day over the last [rateDays] distinct days that logged output on the
/// beam. Woven length is cloth, not warp: warp take-up (crimp) means a beam
/// runs out a little before woven metres reach its length.
List<BeamProgress> beamProgress(Shed shed, {int rateDays = 7}) {
  final out = <BeamProgress>[];
  for (final b in shed.beams) {
    final p = BeamProgress(b);
    final perDay = <String, int>{};
    for (final e in shed.entries) {
      if (e.beamId != b.id) continue;
      p.logs++;
      final cm = cmOf(e, shed);
      if (cm == null) {
        p.unmeasuredLogs++;
        continue;
      }
      p.wovenCm += cm;
      perDay[e.day] = (perDay[e.day] ?? 0) + cm;
    }
    final recent = perDay.keys.toList()..sort();
    final window = recent.length > rateDays
        ? recent.sublist(recent.length - rateDays)
        : recent;
    if (window.isNotEmpty) {
      final sum = window.fold(0, (s, d) => s + perDay[d]!);
      p.cmPerDay = sum ~/ window.length;
    }
    out.add(p);
  }
  out.sort((a, b) {
    if (a.beam.finished != b.beam.finished) return a.beam.finished ? 1 : -1;
    return a.beam.number.compareTo(b.beam.number);
  });
  return out;
}

/// A weaver logged for longer than a limit, on one day or in one week.
class HoursFlag {
  HoursFlag({
    required this.weaver,
    required this.period,
    required this.weekly,
    required this.minutes,
    required this.limit,
  });

  final Weaver weaver;

  /// The day, or the Monday that starts the week.
  final String period;
  final bool weekly;
  final int minutes;
  final int limit;
}

/// Minutes each weaver was on shift per day. A weaver minding four looms in
/// one shift is one shift, not four: per day and shift the longest scheduled
/// time counts, then the shifts of the day are added.
Map<String, Map<String, int>> weaverDayMinutes(Shed shed) {
  final perShift = <String, Map<String, Map<String, int>>>{};
  for (final e in shed.entries) {
    final w = e.weaverId;
    if (w == null) continue;
    final shifts = (perShift[w] ??= {})[e.day] ??= {};
    final key = e.shift.trim().toLowerCase();
    final prev = shifts[key] ?? 0;
    if (e.scheduledMin > prev) shifts[key] = e.scheduledMin;
  }
  return {
    for (final w in perShift.keys)
      w: {
        for (final d in perShift[w]!.keys)
          d: perShift[w]![d]!.values.fold(0, (s, m) => s + m),
      },
  };
}

/// Days and weeks in which a weaver's logged shift time went over the
/// shed's limits (the daily one in force on that day), for days in [q]
/// (weeks: any week touching [q], counted in full). These are logged loom
/// shifts, not an attendance register: they flag a pattern to check, they do
/// not prove hours worked.
List<HoursFlag> hoursFlags(Shed shed, Query q) {
  final s = shed.settings;
  final flags = <HoursFlag>[];
  final days = weaverDayMinutes(shed);
  final firstWeek = weekStart(q.from), lastWeek = weekStart(q.to);
  for (final w in shed.weavers) {
    final perDay = days[w.id];
    if (perDay == null) continue;
    final perWeek = <String, int>{};
    for (final d in perDay.keys) {
      final m = perDay[d]!;
      final wk = weekStart(d);
      perWeek[wk] = (perWeek[wk] ?? 0) + m;
      final limit = s.dailyLimitOn(d);
      if (m > limit && d.compareTo(q.from) >= 0 && d.compareTo(q.to) <= 0) {
        flags.add(
          HoursFlag(
            weaver: w,
            period: d,
            weekly: false,
            minutes: m,
            limit: limit,
          ),
        );
      }
    }
    for (final wk in perWeek.keys) {
      final m = perWeek[wk]!;
      if (m > s.weeklyLimitMin &&
          wk.compareTo(firstWeek) >= 0 &&
          wk.compareTo(lastWeek) <= 0) {
        flags.add(
          HoursFlag(
            weaver: w,
            period: wk,
            weekly: true,
            minutes: m,
            limit: s.weeklyLimitMin,
          ),
        );
      }
    }
  }
  flags.sort((a, b) {
    final c = a.period.compareTo(b.period);
    return c != 0 ? c : a.weaver.name.compareTo(b.weaver.name);
  });
  return flags;
}
