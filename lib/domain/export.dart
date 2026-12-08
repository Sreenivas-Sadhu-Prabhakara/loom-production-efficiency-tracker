/// CSV of the daily log and of a report, for a spreadsheet or the records
/// file.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'efficiency.dart';
import 'format.dart';
import 'model.dart';
import 'reasons.dart';

String _cell(Object? v) {
  final s = v?.toString() ?? '';
  // Leading = + - @ would be run as a formula by a spreadsheet.
  final safe = RegExp(r'^[=+\-@]').hasMatch(s) ? "'$s" : s;
  if (!RegExp(r'[",\n\r]').hasMatch(safe)) return safe;
  return '"${safe.replaceAll('"', '""')}"';
}

String _row(List<Object?> cells) => cells.map(_cell).join(',');

String _pct(double? r) => r == null ? '' : percent(r).replaceAll('%', '');

String _m(int? cm) => cm == null ? '' : metresText(cm);

List<String> _header(Shed shed) => [
  if (shed.settings.shedName.isNotEmpty) _row(['shed', shed.settings.shedName]),
  if (shed.settings.udyamNumber.isNotEmpty)
    _row(['udyam', shed.settings.udyamNumber]),
];

/// One line per log, oldest first: the production register.
String entriesCsv(Shed shed) {
  final rows = shed.entries.toList()
    ..sort((a, b) {
      final c = a.day.compareTo(b.day);
      if (c != 0) return c;
      final l = (shed.loomById(a.loomId)?.name ?? '').compareTo(
        shed.loomById(b.loomId)?.name ?? '',
      );
      return l != 0 ? l : a.shift.compareTo(b.shift);
    });
  return [
    ..._header(shed),
    _row([
      'date',
      'shift',
      'loom',
      'weaver',
      'beam',
      'sort',
      'rated_ppm',
      'scheduled_min',
      'idle_min',
      'run_min',
      'picks',
      'picks_source',
      'metres',
      'metres_source',
      'efficiency_pct',
      'idle_detail',
    ]),
    for (final e in rows)
      () {
        final beam = shed.beamById(e.beamId);
        final picks = picksOf(e, shed);
        final cm = cmOf(e, shed);
        return _row([
          e.day,
          e.shift,
          shed.loomById(e.loomId)?.name ?? e.loomId,
          shed.weaverById(e.weaverId)?.name ?? '',
          beam?.number ?? '',
          beam?.sort ?? '',
          e.ratedPpm,
          e.scheduledMin,
          e.downMin,
          e.runMin,
          picks ?? '',
          e.picks != null ? 'counter' : (picks == null ? '' : 'from metres'),
          _m(cm),
          e.wovenCm != null ? 'measured' : (cm == null ? '' : 'from picks'),
          _pct(totalsOf([e], shed).efficiency),
          [
            for (final s in e.stops)
              '${reasonFor(s.reasonCode).label} ${s.minutes}',
          ].join('; '),
        ]);
      }(),
  ].join('\n');
}

/// The report for [q]: per-loom figures, then the idle-cause Pareto.
String reportCsv(Shed shed, Query q) {
  final entries = q.of(shed);
  final all = totalsOf(entries, shed);
  String line(String name, Totals t) => _row([
    name,
    t.logs,
    t.scheduledMin,
    t.idleMin,
    t.picks,
    t.capacityPicks,
    _pct(t.efficiency),
    _pct(t.utilisation),
    _pct(t.runningEfficiency),
    t.unloggedMin,
    metresText(t.wovenCm),
  ]);
  return [
    ..._header(shed),
    _row(['from', q.from, 'to', q.to]),
    _row([
      'loom',
      'logs',
      'scheduled_min',
      'idle_min',
      'picks',
      'capacity_picks',
      'efficiency_pct',
      'utilisation_pct',
      'running_efficiency_pct',
      'unlogged_min',
      'metres',
    ]),
    for (final (loom, t) in byLoom(entries, shed)) line(loom.name, t),
    line('ALL', all),
    '',
    _row(['idle_cause', 'minutes', 'share_pct', 'cumulative_pct', 'stops']),
    for (final r in idlePareto(entries, shed))
      _row([
        r.label,
        r.minutes,
        _pct(r.share),
        _pct(r.cumulative),
        r.code == unloggedCode ? '' : r.stops,
      ]),
  ].join('\n');
}
