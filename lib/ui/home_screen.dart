import 'package:flutter/material.dart';

import '../domain/efficiency.dart';
import '../domain/format.dart';
import '../domain/model.dart';
import 'app_scope.dart';
import 'entry_form.dart';
import 'report_screen.dart';
import 'setup_screen.dart';
import 'widgets.dart';

/// Three tabs: the day's log, the report, and the shed's setup.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _tab,
          children: [
            DayLog(onSetup: () => setState(() => _tab = 2)),
            const ReportScreen(),
            const SetupScreen(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.edit_note), label: 'Log'),
          NavigationDestination(icon: Icon(Icons.insights), label: 'Report'),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Setup'),
        ],
      ),
    );
  }
}

/// One day of the shed: every loom, what each logged, and a button to log
/// the next shift.
class DayLog extends StatefulWidget {
  const DayLog({required this.onSetup, super.key});

  final VoidCallback onSetup;

  @override
  State<DayLog> createState() => _DayLogState();
}

class _DayLogState extends State<DayLog> {
  String? _day;

  Future<void> _pickDay(String day) async {
    final t = parseIsoDay(day)!;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(t.year, t.month, t.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _day = isoDay(picked));
  }

  void _open(String day, {String? loomId, Entry? existing}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EntryForm(day: day, loomId: loomId, existing: existing),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = ShedScope.of(context);
    final shed = store.shed;
    final day = _day ?? store.today();
    final entries = shed.entriesOn(day);
    final t = totalsOf(entries, shed);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          shed.settings.shedName.isEmpty ? 'Loom log' : shed.settings.shedName,
        ),
      ),
      floatingActionButton: shed.looms.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _open(day),
              icon: const Icon(Icons.add),
              label: const Text('Log production'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (!store.isPersistent)
            const Notice(
              'This device gave the app no storage. Logs work but are '
              'lost when the app closes.',
              error: true,
            ),
          if (store.readFailed)
            const Notice(
              'The record saved on this phone could not be read, so the app '
              'opened empty. Your logs were not deleted: a copy is kept on '
              'this phone. Do not clear the app\'s data. Until this is '
              'solved, write new shifts on paper too.',
              error: true,
            ),
          if (store.saveError != null) Notice(store.saveError!, error: true),
          const HourLimitNotice(),
          Row(
            children: [
              IconButton(
                tooltip: 'Previous day',
                onPressed: () => setState(() => _day = addDays(day, -1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () => _pickDay(day),
                  child: Text(longDay(day), style: text.titleMedium),
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                onPressed: () => setState(() => _day = addDays(day, 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          if (shed.looms.isEmpty) ...[
            const SizedBox(height: 48),
            Text(
              'No looms yet',
              style: text.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Add your looms with their speed in picks per minute, then '
              'log each shift\'s picks or metres and why the loom stood idle.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: widget.onSetup,
              child: const Text('Add your first loom'),
            ),
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FigureTile(
                  label: 'Efficiency',
                  value: percent(t.efficiency),
                  emphasis: true,
                ),
                FigureTile(label: 'Woven', value: metres(t.wovenCm)),
                FigureTile(label: 'Idle', value: hoursMinutes(t.idleMin)),
                FigureTile(
                  label: 'Looms logged',
                  value:
                      '${entries.map((e) => e.loomId).toSet().length}'
                      '/${shed.looms.length}',
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final loom in shed.looms)
              _LoomCard(
                loom: loom,
                entries: [
                  for (final e in entries)
                    if (e.loomId == loom.id) e,
                ],
                onLog: () => _open(day, loomId: loom.id),
                onEdit: (e) => _open(day, existing: e),
              ),
          ],
        ],
      ),
    );
  }
}

class _LoomCard extends StatelessWidget {
  const _LoomCard({
    required this.loom,
    required this.entries,
    required this.onLog,
    required this.onEdit,
  });

  final Loom loom;
  final List<Entry> entries;
  final VoidCallback onLog;
  final void Function(Entry) onEdit;

  @override
  Widget build(BuildContext context) {
    final shed = ShedScope.of(context).shed;
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(loom.name, style: text.titleLarge)),
                Text('${loom.ratedPpm} ppm'),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: onLog,
                  icon: const Icon(Icons.add),
                  label: const Text('Log shift'),
                ),
              ],
            ),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Nothing logged'),
              ),
            for (final e in entries)
              () {
                final t = totalsOf([e], shed);
                final cm = cmOf(e, shed);
                final who = shed.weaverById(e.weaverId)?.name;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: () => onEdit(e),
                  title: Text(
                    '${e.shift}${who == null ? '' : ' · $who'}'
                    ' · ${percent(t.efficiency)}',
                  ),
                  subtitle: Text(
                    '${cm == null ? 'no metres' : metres(cm)} · '
                    'idle ${hoursMinutes(e.downMin)} of '
                    '${hoursMinutes(e.scheduledMin)}',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                );
              }(),
          ],
        ),
      ),
    );
  }
}
