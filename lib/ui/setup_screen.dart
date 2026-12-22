import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/export.dart';
import '../domain/format.dart';
import '../domain/model.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// The shed, its looms, weavers and beams, the hour limits, and the data.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ShedScope.of(context);
    final shed = store.shed;
    final s = shed.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Setup')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          SectionTitle(
            'Looms',
            subtitle: shed.looms.isEmpty
                ? 'Add each loom with the speed it is set to run at.'
                : null,
          ),
          for (final l in shed.looms)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.name),
              subtitle: Text('${l.ratedPpm} picks per minute'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editLoom(context, l),
            ),
          OutlinedButton.icon(
            onPressed: () => _editLoom(context, null),
            icon: const Icon(Icons.add),
            label: Text(
              shed.looms.isEmpty ? 'Add your first loom' : 'Add loom',
            ),
          ),
          const SectionTitle('Weavers'),
          for (final w in shed.weavers)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(w.name),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editWeaver(context, w),
            ),
          OutlinedButton.icon(
            onPressed: () => _editWeaver(context, null),
            icon: const Icon(Icons.add),
            label: const Text('Add weaver'),
          ),
          const SectionTitle(
            'Warp beams',
            subtitle: 'Length and picks per inch turn picks into metres.',
          ),
          for (final b in shed.beams.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${b.number} · ${shed.loomById(b.loomId)?.name ?? '?'}'
                '${b.finished ? ' · finished' : ''}',
              ),
              subtitle: Text(
                '${b.sort.isEmpty ? '' : '${b.sort} · '}'
                '${metres(b.lengthCm)} · ${b.ppi} PPI',
              ),
              trailing: PopupMenuButton<String>(
                tooltip: 'Beam actions',
                onSelected: (a) => _beamAction(context, b, a),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'finish',
                    child: Text(b.finished ? 'Mark not finished' : 'Finished'),
                  ),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: shed.looms.isEmpty ? null : () => _addBeam(context),
            icon: const Icon(Icons.add),
            label: const Text('Gait a new beam'),
          ),
          const SectionTitle('Shed'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.shedName.isEmpty ? 'Shed name not set' : s.shedName),
            subtitle: Text(
              s.udyamNumber.isEmpty ? 'Udyam number not set' : s.udyamNumber,
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editShed(context, s),
          ),
          const HourLimitNotice(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Weaver hour limits'),
            subtitle: Text(
              '${hoursMinutes(s.dailyLimitMin)} a day, '
              '${hoursMinutes(s.weeklyLimitMin)} a week${s.aboveCodeNote}'
              ' — check your State\'s rules',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editLimits(context, s),
          ),
          const SectionTitle(
            'Your data',
            subtitle: 'Kept only on this device. No account, no sync.',
          ),
          OutlinedButton.icon(
            onPressed: shed.entries.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(
                      ClipboardData(text: entriesCsv(shed)),
                    );
                    if (context.mounted) {
                      showMessage(context, 'Production register copied.');
                    }
                  },
            icon: const Icon(Icons.copy_all_outlined),
            label: const Text('Copy production register (CSV)'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              final ok = await confirm(
                context,
                title: 'Delete everything?',
                body:
                    'Every loom, weaver, beam and log on this device is '
                    'removed. There is no other copy.',
                action: 'Delete everything',
              );
              if (ok) await store.deleteEverything();
            },
            child: const Text('Delete everything on this device'),
          ),
        ],
      ),
    );
  }

  static Future<void> _apply(
    BuildContext context,
    Shed Function(Shed) change,
  ) async {
    try {
      await ShedScope.read(context).update(change);
    } on ArgumentError catch (e) {
      if (context.mounted) showMessage(context, errorText(e));
    }
  }

  Future<void> _editLoom(BuildContext context, Loom? loom) async {
    final store = ShedScope.read(context);
    final r = await showDialog<_Result>(
      context: context,
      builder: (_) => _FieldsDialog(
        title: loom == null ? 'Add loom' : 'Edit loom',
        canDelete: loom != null,
        fields: [
          _Field('Loom name or number', loom?.name ?? ''),
          _Field(
            'Speed, picks per minute',
            loom == null ? '' : '${loom.ratedPpm}',
            numeric: true,
            help: 'Changing it affects only shifts logged afterwards.',
          ),
        ],
        build: (v) {
          final ppm = parseWhole(v[1], max: maxPpm);
          if (ppm == null || ppm == 0) {
            throw ArgumentError('Speed must be 1 to $maxPpm picks per minute.');
          }
          return Loom(
            id: loom?.id ?? store.newId('l'),
            name: v[0],
            ratedPpm: ppm,
          );
        },
      ),
    );
    if (r == null || !context.mounted) return;
    await _apply(
      context,
      (s) => r.delete ? s.withoutLoom(loom!.id) : s.withLoom(r.value as Loom),
    );
  }

  Future<void> _editWeaver(BuildContext context, Weaver? w) async {
    final store = ShedScope.read(context);
    final r = await showDialog<_Result>(
      context: context,
      builder: (_) => _FieldsDialog(
        title: w == null ? 'Add weaver' : 'Edit weaver',
        canDelete: w != null,
        fields: [_Field('Name', w?.name ?? '')],
        build: (v) => Weaver(id: w?.id ?? store.newId('w'), name: v[0]),
      ),
    );
    if (r == null || !context.mounted) return;
    await _apply(
      context,
      (s) =>
          r.delete ? s.withoutWeaver(w!.id) : s.withWeaver(r.value as Weaver),
    );
  }

  Future<void> _addBeam(BuildContext context) async {
    final store = ShedScope.read(context);
    final looms = store.shed.looms;
    var loomId = looms.first.id;
    final r = await showDialog<_Result>(
      context: context,
      builder: (_) => _FieldsDialog(
        title: 'Gait a new beam',
        header: StatefulBuilder(
          builder: (c, set) => DropdownButtonFormField<String>(
            initialValue: loomId,
            decoration: const InputDecoration(labelText: 'Loom'),
            items: [
              for (final l in looms)
                DropdownMenuItem(value: l.id, child: Text(l.name)),
            ],
            onChanged: (v) => set(() => loomId = v ?? loomId),
          ),
        ),
        fields: [
          _Field('Beam number', ''),
          _Field('Sort / quality (optional)', ''),
          _Field('Warp length, metres', '', numeric: true),
          _Field('Picks per inch', '', numeric: true),
        ],
        build: (v) {
          final cm = parseMetresToCm(v[2], maxCm: maxBeamCm);
          if (cm == null || cm == 0) {
            throw ArgumentError('Warp length like 1000 or 1250.5 metres.');
          }
          final ppi = parseWhole(v[3], max: maxPpi);
          if (ppi == null || ppi == 0) {
            throw ArgumentError('Picks per inch must be 1 to $maxPpi.');
          }
          return Beam(
            id: store.newId('b'),
            loomId: loomId,
            number: v[0],
            sort: v[1].trim(),
            lengthCm: cm,
            ppi: ppi,
          );
        },
      ),
    );
    if (r == null || !context.mounted) return;
    await _apply(context, (s) => s.withBeam(r.value as Beam));
  }

  Future<void> _beamAction(BuildContext context, Beam b, String action) async {
    if (action == 'finish') {
      await _apply(
        context,
        (s) => s.withBeam(b.copyWith(finished: !b.finished)),
      );
    } else {
      await _apply(context, (s) => s.withoutBeam(b.id));
    }
  }

  Future<void> _editShed(BuildContext context, Settings s) async {
    final r = await showDialog<_Result>(
      context: context,
      builder: (_) => _FieldsDialog(
        title: 'Shed',
        fields: [
          _Field('Shed / unit name', s.shedName),
          _Field(
            'Udyam Registration Number',
            s.udyamNumber,
            help: 'As on the certificate: UDYAM-XX-00-0000000',
          ),
        ],
        build: (v) {
          final udyam = v[1].trim().toUpperCase();
          if (udyam.isNotEmpty && !looksLikeUdyam(udyam)) {
            throw ArgumentError(
              'That does not look like UDYAM-XX-00-0000000. Leave it blank '
              'if you are not registered.',
            );
          }
          return Settings(
            shedName: v[0].trim(),
            udyamNumber: udyam,
            dailyLimitMin: s.dailyLimitMin,
            dailyLimitBeforeOshMin: s.dailyLimitBeforeOshMin,
            weeklyLimitMin: s.weeklyLimitMin,
          );
        },
      ),
    );
    if (r == null || !context.mounted) return;
    await _apply(context, (x) => x.withSettings(r.value as Settings));
  }

  Future<void> _editLimits(BuildContext context, Settings s) async {
    final r = await showDialog<_Result>(
      context: context,
      builder: (_) => _FieldsDialog(
        title: 'Weaver hour limits',
        note:
            'Since 21 Nov 2025 the limit is 8 hours a day for sheds with 10 '
            'or more workers (OSH Code, 2020, section 25). Overtime is paid '
            'at twice the wage rate (section 27). The central rules count it '
            'above 8 hours a day for daily-paid workers and above 48 a week '
            'for others. Check your State\'s rules. The daily limit you set counts from 21 Nov 2025; earlier '
            'days keep ${hoursMinutes(s.dailyLimitBeforeOshMin ?? s.dailyLimitMin)}.',
        fields: [
          _Field('Hours a day', hoursText(s.dailyLimitMin), numeric: true),
          _Field('Hours a week', '${s.weeklyLimitMin ~/ 60}', numeric: true),
        ],
        build: (v) {
          final day = parseHoursToMinutes(v[0]);
          final week = parseWhole(v[1], max: 168);
          if (day == null) throw ArgumentError('Hours a day like 8 or 7:30.');
          if (week == null || week == 0) {
            throw ArgumentError('Hours a week must be 1 to 168.');
          }
          return s.withLimits(dailyMin: day, weeklyMin: week * 60);
        },
      ),
    );
    if (r == null || !context.mounted) return;
    await _apply(context, (x) => x.withSettings(r.value as Settings));
  }
}

/// Shown while the saved daily limit is the old law's: says which figure is
/// out of date and since when, and changes it only when the owner taps.
class HourLimitNotice extends StatelessWidget {
  const HourLimitNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final s = ShedScope.of(context).shed.settings;
    if (!s.dailyLimitOutdated) return const SizedBox.shrink();
    final saved = hoursMinutes(s.dailyLimitMin);
    final now = hoursMinutes(Settings.defaultDailyLimitMin);
    void choose(int dailyMin) => SetupScreen._apply(
      context,
      (x) => x.withSettings(x.settings.withLimits(dailyMin: dailyMin)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Notice(
          'Your saved weaver limit of $saved a day is out of date since '
          '21 Nov 2025. For sheds with 10 or more workers the limit is now '
          '$now a day (OSH Code, 2020, section 25; it replaced the Factories '
          'Act, 1948). Until you change it, a '
          'day of more than $now and up to $saved is not flagged. Check your '
          'State\'s rules. Days before 21 Nov 2025 keep $saved.',
          error: true,
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed: () => choose(Settings.defaultDailyLimitMin),
              child: Text('Use $now a day'),
            ),
            TextButton(
              onPressed: () => choose(s.dailyLimitMin),
              child: Text('Keep $saved'),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _Field {
  _Field(this.label, this.initial, {this.numeric = false, this.help});

  final String label;
  final String initial;
  final bool numeric;
  final String? help;
}

class _Result {
  const _Result(this.value, {this.delete = false});

  final Object? value;
  final bool delete;
}

/// A small form in a dialog. [build] turns the typed text into the value,
/// or throws [ArgumentError] whose message is shown under the fields.
class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog({
    required this.title,
    required this.fields,
    required this.build,
    this.header,
    this.note,
    this.canDelete = false,
  });

  final String title;
  final List<_Field> fields;
  final Object Function(List<String>) build;
  final Widget? header;
  final String? note;
  final bool canDelete;

  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  late final List<TextEditingController> _c = [
    for (final f in widget.fields) TextEditingController(text: f.initial),
  ];
  String? _error;

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    try {
      final v = widget.build([for (final c in _c) c.text]);
      Navigator.pop(context, _Result(v));
    } on ArgumentError catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.note != null) ...[
            Text(widget.note!),
            const SizedBox(height: 12),
          ],
          if (widget.header != null) ...[
            widget.header!,
            const SizedBox(height: 12),
          ],
          for (var i = 0; i < _c.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _c[i],
                autofocus: i == 0,
                keyboardType: widget.fields[i].numeric
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.text,
                decoration: InputDecoration(
                  labelText: widget.fields[i].label,
                  helperText: widget.fields[i].help,
                  helperMaxLines: 3,
                ),
              ),
            ),
          if (_error != null) Notice(_error!, error: true),
        ],
      ),
      actions: [
        if (widget.canDelete)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _Result(null, delete: true)),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
