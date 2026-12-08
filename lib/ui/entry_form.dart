import 'package:flutter/material.dart';

import '../domain/efficiency.dart';
import '../domain/format.dart';
import '../domain/model.dart';
import '../domain/reasons.dart';
import 'app_scope.dart';
import 'widgets.dart';

const List<String> _shifts = ['Day', 'Night', 'General'];

/// Log one loom for one shift, or correct a log. The figures update as the
/// numbers are typed, so a wrong pick count shows up before it is saved.
class EntryForm extends StatefulWidget {
  const EntryForm({required this.day, this.loomId, this.existing, super.key});

  final String day;
  final String? loomId;
  final Entry? existing;

  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  late String _day;
  String? _loomId;
  late String _shift;
  String? _weaverId;
  String? _beamId;
  final _hours = TextEditingController();
  final _picks = TextEditingController();
  final _metres = TextEditingController();
  final Map<String, TextEditingController> _idle = {
    for (final r in idleReasons) r.code: TextEditingController(),
  };
  String? _saveError;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final shed = ShedScope.read(context).shed;
    final e = widget.existing;
    _day = e?.day ?? widget.day;
    if (e != null) {
      _loomId = e.loomId;
      _shift = e.shift;
      _weaverId = e.weaverId;
      _beamId = e.beamId;
      _hours.text = hoursText(e.scheduledMin);
      if (e.picks != null) _picks.text = '${e.picks}';
      if (e.wovenCm != null) _metres.text = metresText(e.wovenCm!);
      for (final s in e.stops) {
        _idle[s.reasonCode]?.text = '${s.minutes}';
      }
    } else {
      _shift = 'Day';
      _hours.text = '12';
      _selectLoom(shed, widget.loomId ?? shed.looms.firstOrNull?.id);
    }
  }

  /// A new log starts from the loom's last one: same hours, weaver and beam,
  /// and the first shift not yet logged that day.
  void _selectLoom(Shed shed, String? loomId) {
    _loomId = loomId;
    if (loomId == null) return;
    final past = [
      for (final e in shed.entries)
        if (e.loomId == loomId && e.id != widget.existing?.id) e,
    ]..sort((a, b) => a.day.compareTo(b.day));
    final active = shed.activeBeams(loomId);
    if (widget.existing == null) {
      final last = past.lastOrNull;
      if (last != null) {
        _hours.text = hoursText(last.scheduledMin);
        _weaverId = last.weaverId;
      }
      final taken = {
        for (final e in past)
          if (e.day == _day) e.shift.toLowerCase(),
      };
      _shift = _shifts.firstWhere(
        (s) => !taken.contains(s.toLowerCase()),
        orElse: () => _shift,
      );
    }
    if (!active.any((b) => b.id == _beamId)) {
      _beamId = active.firstOrNull?.id;
    }
  }

  @override
  void dispose() {
    for (final c in [_hours, _picks, _metres, ..._idle.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The log as typed, or the reason it cannot be one.
  ({Entry? entry, String? problem}) _build(Shed shed) {
    final loom = _loomId == null ? null : shed.loomById(_loomId!);
    if (loom == null) return (entry: null, problem: 'Pick a loom.');
    final minutes = parseHoursToMinutes(_hours.text);
    if (minutes == null) {
      return (entry: null, problem: 'Hours like 12, 8 or 7:30.');
    }
    int? picks, cm;
    if (_picks.text.trim().isNotEmpty) {
      picks = parseWhole(_picks.text);
      if (picks == null) {
        return (entry: null, problem: 'Picks must be a whole number.');
      }
    }
    if (_metres.text.trim().isNotEmpty) {
      cm = parseMetresToCm(_metres.text);
      if (cm == null) {
        return (entry: null, problem: 'Metres like 42 or 42.5.');
      }
    }
    final stops = <Stop>[];
    for (final r in idleReasons) {
      final raw = _idle[r.code]!.text.trim();
      if (raw.isEmpty) continue;
      final m = parseWhole(raw, max: maxShiftMinutes);
      if (m == null) {
        return (entry: null, problem: '${r.label}: whole minutes only.');
      }
      if (m > 0) stops.add(Stop(r.code, m));
    }
    final e = widget.existing;
    try {
      return (
        entry: Entry(
          id: e?.id ?? 'new',
          day: _day,
          shift: _shift,
          loomId: loom.id,
          // Keep the speed a past log was made at unless the loom changed.
          ratedPpm: e != null && e.loomId == loom.id
              ? e.ratedPpm
              : loom.ratedPpm,
          scheduledMin: minutes,
          weaverId: _weaverId,
          beamId: _beamId,
          picks: picks,
          wovenCm: cm,
          stops: stops,
        ),
        problem: null,
      );
    } on ArgumentError catch (err) {
      return (entry: null, problem: errorText(err));
    }
  }

  Future<void> _save(Entry draft) async {
    final store = ShedScope.read(context);
    final entry = widget.existing != null
        ? draft
        : Entry(
            id: store.newId('e'),
            day: draft.day,
            shift: draft.shift,
            loomId: draft.loomId,
            ratedPpm: draft.ratedPpm,
            scheduledMin: draft.scheduledMin,
            weaverId: draft.weaverId,
            beamId: draft.beamId,
            picks: draft.picks,
            wovenCm: draft.wovenCm,
            stops: draft.stops,
          );
    try {
      await store.update((s) => s.withEntry(entry));
    } on ArgumentError catch (err) {
      setState(() => _saveError = errorText(err));
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: 'Delete this log?',
      body: 'It is removed from every report. This cannot be undone.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    final store = ShedScope.read(context);
    await store.update((s) => s.withoutEntry(widget.existing!.id));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickDay() async {
    final t = parseIsoDay(_day)!;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(t.year, t.month, t.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _day = isoDay(picked));
  }

  @override
  Widget build(BuildContext context) {
    final shed = ShedScope.of(context).shed;
    final built = _build(shed);
    final draft = built.entry;
    final beams = _loomId == null
        ? const <Beam>[]
        : [
            ...shed.activeBeams(_loomId!),
            // A finished beam already on this log stays selectable.
            if (_beamId != null && shed.beamById(_beamId)?.finished == true)
              shed.beamById(_beamId)!,
          ];
    final shifts = {..._shifts, _shift}.toList();
    void changed(String _) => setState(() => _saveError = null);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Log production' : 'Edit log'),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: 'Delete log',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Date'),
            subtitle: Text(longDay(_day)),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: _pickDay,
          ),
          DropdownButtonFormField<String>(
            key: ValueKey('loom-$_loomId'),
            initialValue: _loomId,
            decoration: const InputDecoration(labelText: 'Loom'),
            items: [
              for (final l in shed.looms)
                DropdownMenuItem(
                  value: l.id,
                  child: Text('${l.name} · ${l.ratedPpm} ppm'),
                ),
            ],
            onChanged: (v) => setState(() {
              _selectLoom(shed, v);
              _saveError = null;
            }),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final s in shifts)
                ChoiceChip(
                  label: Text(s),
                  selected: s == _shift,
                  onSelected: (_) => setState(() {
                    _shift = s;
                    _saveError = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _hours,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Hours the loom was meant to run',
              helperText: 'Shift length less rest breaks, e.g. 12 or 7:30',
            ),
            onChanged: changed,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: ValueKey('weaver-$_loomId'),
            initialValue: _weaverId,
            decoration: const InputDecoration(labelText: 'Weaver'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Not recorded')),
              for (final w in shed.weavers)
                DropdownMenuItem(value: w.id, child: Text(w.name)),
            ],
            onChanged: (v) => setState(() => _weaverId = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: ValueKey('beam-$_loomId-$_beamId'),
            initialValue: _beamId,
            decoration: const InputDecoration(labelText: 'Warp beam'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Not recorded')),
              for (final b in beams)
                DropdownMenuItem(
                  value: b.id,
                  child: Text(
                    '${b.number}${b.sort.isEmpty ? '' : ' · ${b.sort}'}'
                    ' · ${b.ppi} PPI',
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _beamId = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _picks,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Picks (counter)',
                  ),
                  onChanged: changed,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _metres,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Metres woven'),
                  onChanged: changed,
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Enter either one. With a beam picked, the other is worked '
              'out from its picks per inch.',
            ),
          ),
          const SectionTitle(
            'Idle minutes',
            subtitle: 'Only the reasons that stopped the loom this shift.',
          ),
          for (final r in idleReasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: Text(r.label)),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _idle[r.code],
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.end,
                      decoration: InputDecoration(
                        hintText: 'min',
                        isDense: true,
                        semanticCounterText: r.label,
                      ),
                      onChanged: changed,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          if (draft != null) _Preview(entry: draft, shed: shed),
          if (built.problem != null) Notice(built.problem!),
          if (_saveError != null) Notice(_saveError!, error: true),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: draft == null ? null : () => _save(draft),
            child: const Text('Save log'),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.entry, required this.shed});

  final Entry entry;
  final Shed shed;

  @override
  Widget build(BuildContext context) {
    final t = totalsOf([entry], shed);
    final cm = cmOf(entry, shed);
    final picks = picksOf(entry, shed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FigureTile(
              label: 'Efficiency',
              value: percent(t.efficiency),
              emphasis: true,
            ),
            FigureTile(label: 'Utilisation', value: percent(t.utilisation)),
            FigureTile(
              label: 'Running eff.',
              value: percent(t.runningEfficiency),
            ),
            FigureTile(label: 'Woven', value: cm == null ? '—' : metres(cm)),
          ],
        ),
        const SizedBox(height: 8),
        if (picks == null)
          const Notice(
            'No pick count and no beam: efficiency cannot be worked out. '
            'Enter the picks, or pick the beam so metres convert to picks.',
          )
        else if (t.overSpeedLogs > 0)
          const Notice(
            'More picks than the loom can make at its rated speed in the '
            'running time. Check the count, the hours, or the loom speed.',
            error: true,
          )
        else
          Text(
            'Capacity ${grouped(t.capacityPicks)} picks · '
            'unlogged stops / slow running ${hoursMinutes(t.unloggedMin)}',
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}
