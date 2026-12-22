import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/efficiency.dart';
import '../domain/export.dart';
import '../domain/format.dart';
import '../domain/model.dart';
import '../domain/reasons.dart';
import 'app_scope.dart';
import 'setup_screen.dart';
import 'widgets.dart';

/// Efficiency, idle causes and output trend for a period, for the whole shed
/// or one loom.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  int _days = 7;
  String? _loomId;

  @override
  Widget build(BuildContext context) {
    final store = ShedScope.of(context);
    final shed = store.shed;
    final today = store.today();
    final loomId = shed.loomById(_loomId ?? '') == null ? null : _loomId;
    final q = Query(from: addDays(today, 1 - _days), to: today, loomId: loomId);
    final entries = q.of(shed);
    final t = totalsOf(entries, shed);
    final prev = totalsOf(q.previous().of(shed), shed);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Report'),
        actions: [
          IconButton(
            tooltip: 'Copy report (CSV)',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: reportCsv(shed, q)));
              if (context.mounted) {
                showMessage(context, 'Report copied as CSV.');
              }
            },
            icon: const Icon(Icons.copy_all_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (d, label) in const [
                (1, 'Today'),
                (7, '7 days'),
                (30, '30 days'),
                (90, '90 days'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _days == d,
                  onSelected: (_) => setState(() => _days = d),
                ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: loomId,
            decoration: const InputDecoration(labelText: 'Looms'),
            items: [
              const DropdownMenuItem(value: null, child: Text('All looms')),
              for (final l in shed.looms)
                DropdownMenuItem(value: l.id, child: Text(l.name)),
            ],
            onChanged: (v) => setState(() => _loomId = v),
          ),
          const SizedBox(height: 8),
          Text('${longDay(q.from)} – ${longDay(q.to)}'),
          const SizedBox(height: 8),
          const HourLimitNotice(),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 32),
              child: Text(
                'Nothing logged in this period.',
                textAlign: TextAlign.center,
              ),
            )
          else ...[
            const SizedBox(height: 12),
            _Headline(t: t, prev: prev, days: _days),
            _DailyTrend(rows: byDay(shed, q)),
            _Pareto(entries: entries, shed: shed),
            if (loomId == null) _LoomTable(rows: byLoom(entries, shed)),
            _WeaverTable(rows: byWeaver(entries, shed)),
            _HoursFlags(flags: hoursFlags(shed, q), shed: shed),
          ],
          _Beams(
            rows: [
              for (final p in beamProgress(shed))
                if (loomId == null || p.beam.loomId == loomId) p,
            ],
            shed: shed,
          ),
        ],
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline({required this.t, required this.prev, required this.days});

  final Totals t;
  final Totals prev;
  final int days;

  @override
  Widget build(BuildContext context) {
    final before = days == 1 ? 'yesterday' : 'the $days days before';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FigureTile(
              label: 'Loom efficiency',
              value: percent(t.efficiency),
              emphasis: true,
            ),
            FigureTile(label: 'Utilisation', value: percent(t.utilisation)),
            FigureTile(
              label: 'Running efficiency',
              value: percent(t.runningEfficiency),
            ),
            FigureTile(label: 'Woven', value: metres(t.wovenCm)),
            FigureTile(label: 'Picks', value: grouped(t.picks)),
            FigureTile(label: 'Idle (logged)', value: hoursMinutes(t.idleMin)),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Efficiency ${pointsChange(prev.efficiency, t.efficiency)} on '
          '$before (${percent(prev.efficiency)}). '
          'Cloth ${metres(t.wovenCm)} against ${metres(prev.wovenCm)}.',
        ),
        if (t.countedLogs < t.logs)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Notice(
              '${t.logs - t.countedLogs} of ${t.logs} logs have no pick '
              'count and no beam, so they are left out of efficiency '
              '(their idle time still counts in utilisation).',
            ),
          ),
        if (t.overSpeedLogs > 0)
          Notice(
            '${t.overSpeedLogs} log(s) show more picks than the loom can '
            'make at its rated speed. Check the count or the loom speed.',
            error: true,
          ),
        if (t.unmeasuredLogs > 0)
          Notice(
            '${t.unmeasuredLogs} log(s) have no metres: no measure and no '
            'beam to convert picks. Woven metres are short by that much.',
          ),
      ],
    );
  }
}

class _DailyTrend extends StatelessWidget {
  const _DailyTrend({required this.rows});

  final List<(String, Totals)> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.length < 2) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          'Day by day',
          subtitle: 'Efficiency, and cloth woven, per day.',
        ),
        for (final (day, t) in rows.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(width: 64, child: Text(shortDay(day))),
                Expanded(
                  child: t.logs == 0
                      ? const Text('not logged')
                      : RatioBar(ratio: t.efficiency),
                ),
                SizedBox(
                  width: 96,
                  child: Text(
                    t.logs == 0 ? '' : metres(t.wovenCm),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Pareto extends StatelessWidget {
  const _Pareto({required this.entries, required this.shed});

  final List<Entry> entries;
  final Shed shed;

  @override
  Widget build(BuildContext context) {
    final rows = idlePareto(entries, shed);
    final owners = idleByOwner(entries);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          'Why looms stood idle',
          subtitle:
              'Lost minutes by cause, biggest first, with the running '
              'total. Unlogged = what the counter says was lost beyond '
              'the stops written down.',
        ),
        if (rows.isEmpty) const Text('No lost time in this period.'),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${r.label} · ${hoursMinutes(r.minutes)}'
                  '${r.code == unloggedCode ? '' : ' · ${r.stops}× on ${r.looms} loom(s)'}'
                  ' · cum. ${percent(r.cumulative)}',
                ),
                RatioBar(ratio: r.share),
              ],
            ),
          ),
        if (owners.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Logged idle time by who has to act: ${[for (final (o, m) in owners) '${ownerLabels[o]} ${hoursMinutes(m)}'].join(' · ')}',
          ),
        ],
      ],
    );
  }
}

class _LoomTable extends StatelessWidget {
  const _LoomTable({required this.rows});

  final List<(Loom, Totals)> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Looms', subtitle: 'Lowest efficiency first.'),
        for (final (loom, t) in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(loom.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RatioBar(ratio: t.efficiency),
                Text(
                  '${metres(t.wovenCm)} · idle ${hoursMinutes(t.idleMin)}'
                  ' · unlogged ${hoursMinutes(t.unloggedMin)}'
                  ' · utilisation ${percent(t.utilisation)}',
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WeaverTable extends StatelessWidget {
  const _WeaverTable({required this.rows});

  final List<(Weaver, Totals)> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          'Weavers',
          subtitle:
              'Efficiency of the looms each weaver ran. Power cuts and '
              'yarn faults count against it too: read with the idle causes.',
        ),
        for (final (w, t) in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(w.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RatioBar(ratio: t.efficiency),
                Text(
                  '${metres(t.wovenCm)} · ${t.logs} loom-shifts on '
                  '${t.days.length} day(s)',
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _HoursFlags extends StatelessWidget {
  const _HoursFlags({required this.flags, required this.shed});

  final List<HoursFlag> flags;
  final Shed shed;

  @override
  Widget build(BuildContext context) {
    if (flags.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          'Weaver hours over the limit',
          subtitle:
              'Logged shift time above ${hoursMinutes(shed.settings.dailyLimitMin)}'
              ' a day or ${hoursMinutes(shed.settings.weeklyLimitMin)} a week '
              '(set in Setup; check your State\'s rules)'
              '${shed.settings.aboveCodeNote}.',
        ),
        for (final f in flags)
          Text(
            '${f.weaver.name}: ${hoursMinutes(f.minutes)} '
            '${f.weekly ? 'in the week of ${shortDay(f.period)}' : 'on ${shortDay(f.period)}'}',
          ),
      ],
    );
  }
}

class _Beams extends StatelessWidget {
  const _Beams({required this.rows, required this.shed});

  final List<BeamProgress> rows;
  final Shed shed;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          'Warp beams',
          subtitle:
              'Cloth woven against beam length. Warp take-up means a beam '
              'runs out a little before this reaches 100%.',
        ),
        for (final p in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${p.beam.number} on '
              '${shed.loomById(p.beam.loomId)?.name ?? '?'}'
              '${p.beam.finished ? ' · finished' : ''}',
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RatioBar(ratio: p.done),
                Text(
                  '${metres(p.wovenCm)} of ${metres(p.beam.lengthCm)}'
                  '${p.beam.finished ? '' : _left(p)}',
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _left(BeamProgress p) {
    final d = p.daysLeft;
    if (d == null) return ' · no output yet';
    if (d == 0) return ' · length reached';
    return ' · ${metres(p.remainingCm)} left, about $d day(s) '
        'at ${metres(p.cmPerDay!)}/day';
  }
}
