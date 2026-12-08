/// Looms, weavers, warp beams and the daily production log: everything the
/// app records, and the only ways it changes.
///
/// Every value is immutable. Every change returns a new [Shed] or throws
/// [ArgumentError] with a message a supervisor can act on, so a bad entry
/// never reaches the record.
///
/// Lengths are whole centimetres, times whole minutes, picks whole picks:
/// `int` throughout, never floating point.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'format.dart';
import 'reasons.dart';

/// Fastest loom speed accepted, in picks per minute. Air-jets run near 1,000;
/// anything above this is a typing slip.
const int maxPpm = 2000;

/// Longest single log: one loom, one calendar day.
const int maxShiftMinutes = 24 * 60;

/// Densest weave accepted, picks per inch.
const int maxPpi = 400;

/// Longest beam accepted: 50 km of warp, in centimetres.
const int maxBeamCm = 5000000;

String _need(String value, String what) {
  final t = value.trim();
  if (t.isEmpty) throw ArgumentError('$what is required.');
  return t;
}

T? _parse<T>(T Function() build) {
  try {
    return build();
  } on ArgumentError {
    return null;
  } on TypeError {
    return null;
  }
}

/// One loom in the shed.
class Loom {
  Loom({required this.id, required String name, required this.ratedPpm})
    : name = _need(name, 'Loom name') {
    if (ratedPpm <= 0 || ratedPpm > maxPpm) {
      throw ArgumentError('Speed must be 1 to $maxPpm picks per minute.');
    }
  }

  final String id;
  final String name;

  /// Picks per minute the loom is set to run at (the "RPM" on the board).
  /// The basis of efficiency: it is what full output means for this loom.
  final int ratedPpm;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'ratedPpm': ratedPpm,
  };

  static Loom? fromJson(Object? r) => r is Map
      ? _parse(
          () => Loom(
            id: r['id'] as String,
            name: r['name'] as String,
            ratedPpm: r['ratedPpm'] as int,
          ),
        )
      : null;
}

class Weaver {
  Weaver({required this.id, required String name})
    : name = _need(name, 'Weaver name');

  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  static Weaver? fromJson(Object? r) => r is Map
      ? _parse(() => Weaver(id: r['id'] as String, name: r['name'] as String))
      : null;
}

/// A warp beam gaited on a loom: its length sets how much cloth it can give,
/// and the picks per inch of the sort turns a pick count into metres.
class Beam {
  Beam({
    required this.id,
    required this.loomId,
    required String number,
    this.sort = '',
    required this.lengthCm,
    required this.ppi,
    this.finished = false,
  }) : number = _need(number, 'Beam number') {
    if (lengthCm <= 0 || lengthCm > maxBeamCm) {
      throw ArgumentError('Beam length must be more than 0 m.');
    }
    if (ppi <= 0 || ppi > maxPpi) {
      throw ArgumentError('Picks per inch must be 1 to $maxPpi.');
    }
  }

  final String id;
  final String loomId;
  final String number;

  /// The cloth quality being woven, as the shed names it ("60s sheeting").
  final String sort;

  /// Warp length on the beam, in centimetres.
  final int lengthCm;

  /// Picks per inch of the sort being woven.
  final int ppi;

  /// Cut off and doffed: no more entries can be logged against it.
  final bool finished;

  Beam copyWith({bool? finished}) => Beam(
    id: id,
    loomId: loomId,
    number: number,
    sort: sort,
    lengthCm: lengthCm,
    ppi: ppi,
    finished: finished ?? this.finished,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'loomId': loomId,
    'number': number,
    'sort': sort,
    'lengthCm': lengthCm,
    'ppi': ppi,
    'finished': finished,
  };

  static Beam? fromJson(Object? r) => r is Map
      ? _parse(
          () => Beam(
            id: r['id'] as String,
            loomId: r['loomId'] as String,
            number: r['number'] as String,
            sort: (r['sort'] as String?) ?? '',
            lengthCm: r['lengthCm'] as int,
            ppi: r['ppi'] as int,
            finished: (r['finished'] as bool?) ?? false,
          ),
        )
      : null;
}

/// Minutes a loom stood idle for one reason within one log.
class Stop {
  Stop(this.reasonCode, this.minutes) {
    if (!isKnownReason(reasonCode)) {
      throw ArgumentError('Unknown idle reason "$reasonCode".');
    }
    if (minutes <= 0) throw ArgumentError('Idle minutes must be above 0.');
  }

  final String reasonCode;
  final int minutes;

  Map<String, Object?> toJson() => {'reason': reasonCode, 'minutes': minutes};

  static Stop? fromJson(Object? r) => r is Map
      ? _parse(() => Stop(r['reason'] as String, r['minutes'] as int))
      : null;
}

/// One loom, one shift, one day: what the pick counter or the cloth measure
/// said, who wove it, which beam, and why the loom stood idle.
class Entry {
  Entry({
    required this.id,
    required this.day,
    required this.shift,
    required this.loomId,
    required this.ratedPpm,
    required this.scheduledMin,
    this.weaverId,
    this.beamId,
    this.picks,
    this.wovenCm,
    this.stops = const [],
  }) {
    if (!isIsoDay(day)) throw ArgumentError('Date "$day" is not a real date.');
    _need(shift, 'Shift');
    if (scheduledMin <= 0 || scheduledMin > maxShiftMinutes) {
      throw ArgumentError('Shift length must be 1 to $maxShiftMinutes min.');
    }
    if (ratedPpm <= 0 || ratedPpm > maxPpm) {
      throw ArgumentError('Speed must be 1 to $maxPpm picks per minute.');
    }
    if (picks == null && wovenCm == null) {
      throw ArgumentError('Enter the pick count or the metres woven.');
    }
    if ((picks ?? 0) < 0 || (wovenCm ?? 0) < 0) {
      throw ArgumentError('Picks and metres cannot be negative.');
    }
    if (downMin > scheduledMin) {
      throw ArgumentError(
        'Idle time (${hoursMinutes(downMin)}) is longer than the shift '
        '(${hoursMinutes(scheduledMin)}).',
      );
    }
  }

  final String id;
  final String day;

  /// "Day", "Night", "General" or whatever the shed calls it. Two logs for
  /// the same loom, day and shift are refused as a double entry.
  final String shift;
  final String loomId;

  /// Copied from the loom when logged, so re-rating a loom later does not
  /// rewrite past efficiency.
  final int ratedPpm;

  /// Minutes the loom was meant to run in this shift (not the rest breaks).
  final int scheduledMin;

  final String? weaverId;
  final String? beamId;

  /// From the pick counter. `null` when the loom has none (most handlooms).
  final int? picks;

  /// Measured cloth. `null` when only the pick count was taken.
  final int? wovenCm;

  final List<Stop> stops;

  int get downMin => stops.fold(0, (s, x) => s + x.minutes);

  int get runMin => scheduledMin - downMin;

  Map<String, Object?> toJson() => {
    'id': id,
    'day': day,
    'shift': shift,
    'loomId': loomId,
    'ratedPpm': ratedPpm,
    'scheduledMin': scheduledMin,
    'weaverId': weaverId,
    'beamId': beamId,
    'picks': picks,
    'wovenCm': wovenCm,
    'stops': [for (final s in stops) s.toJson()],
  };

  static Entry? fromJson(Object? r) {
    if (r is! Map) return null;
    final rawStops = r['stops'];
    final stops = <Stop>[];
    if (rawStops is List) {
      for (final s in rawStops) {
        final stop = Stop.fromJson(s);
        if (stop == null) return null; // a half-read entry would skew totals
        stops.add(stop);
      }
    }
    return _parse(
      () => Entry(
        id: r['id'] as String,
        day: r['day'] as String,
        shift: r['shift'] as String,
        loomId: r['loomId'] as String,
        ratedPpm: r['ratedPpm'] as int,
        scheduledMin: r['scheduledMin'] as int,
        weaverId: r['weaverId'] as String?,
        beamId: r['beamId'] as String?,
        picks: r['picks'] as int?,
        wovenCm: r['wovenCm'] as int?,
        stops: stops,
      ),
    );
  }
}

/// The shed's own details and the hour limits it checks weavers against.
class Settings {
  Settings({
    this.shedName = '',
    this.udyamNumber = '',
    this.dailyLimitMin = defaultDailyLimitMin,
    this.weeklyLimitMin = defaultWeeklyLimitMin,
  }) {
    if (dailyLimitMin <= 0 || dailyLimitMin > maxShiftMinutes) {
      throw ArgumentError('Daily limit must be 1 to 24 hours.');
    }
    if (weeklyLimitMin <= 0 || weeklyLimitMin > 7 * maxShiftMinutes) {
      throw ArgumentError('Weekly limit must be 1 to 168 hours.');
    }
  }

  /// Defaults are the adult limits in the Factories Act, 1948 (s.54: nine
  /// hours a day; s.51: forty-eight hours a week). States amend these and
  /// the OSH Code, 2020 consolidates the Act, so both are editable.
  static const int defaultDailyLimitMin = 9 * 60;
  static const int defaultWeeklyLimitMin = 48 * 60;

  final String shedName;
  final String udyamNumber;
  final int dailyLimitMin;
  final int weeklyLimitMin;

  Map<String, Object?> toJson() => {
    'shedName': shedName,
    'udyamNumber': udyamNumber,
    'dailyLimitMin': dailyLimitMin,
    'weeklyLimitMin': weeklyLimitMin,
  };

  static Settings fromJson(Object? r) {
    if (r is! Map) return Settings();
    return _parse(
          () => Settings(
            shedName: (r['shedName'] as String?) ?? '',
            udyamNumber: (r['udyamNumber'] as String?) ?? '',
            dailyLimitMin: (r['dailyLimitMin'] as int?) ?? defaultDailyLimitMin,
            weeklyLimitMin:
                (r['weeklyLimitMin'] as int?) ?? defaultWeeklyLimitMin,
          ),
        ) ??
        Settings();
  }
}

/// The whole record.
class Shed {
  Shed({
    Settings? settings,
    this.looms = const [],
    this.weavers = const [],
    this.beams = const [],
    this.entries = const [],
  }) : settings = settings ?? Settings();

  static final Shed empty = Shed();

  final Settings settings;
  final List<Loom> looms;
  final List<Weaver> weavers;
  final List<Beam> beams;
  final List<Entry> entries;

  Loom? loomById(String id) => _find(looms, (l) => l.id == id);
  Weaver? weaverById(String? id) =>
      id == null ? null : _find(weavers, (w) => w.id == id);
  Beam? beamById(String? id) =>
      id == null ? null : _find(beams, (b) => b.id == id);

  static T? _find<T>(List<T> xs, bool Function(T) test) {
    for (final x in xs) {
      if (test(x)) return x;
    }
    return null;
  }

  /// Beams still on [loomId], newest first.
  List<Beam> activeBeams(String loomId) => [
    for (final b in beams.reversed)
      if (b.loomId == loomId && !b.finished) b,
  ];

  List<Entry> entriesOn(String day) => [
    for (final e in entries)
      if (e.day == day) e,
  ];

  Shed _copy({
    Settings? settings,
    List<Loom>? looms,
    List<Weaver>? weavers,
    List<Beam>? beams,
    List<Entry>? entries,
  }) => Shed(
    settings: settings ?? this.settings,
    looms: looms ?? this.looms,
    weavers: weavers ?? this.weavers,
    beams: beams ?? this.beams,
    entries: entries ?? this.entries,
  );

  static List<T> _upsert<T>(List<T> xs, T x, String Function(T) id) {
    final i = xs.indexWhere((y) => id(y) == id(x));
    return i < 0 ? [...xs, x] : ([...xs]..[i] = x);
  }

  Shed withSettings(Settings s) => _copy(settings: s);

  /// Adds or replaces a loom. Names must be unique: "Loom 7" twice on the
  /// board is how entries end up against the wrong loom.
  Shed withLoom(Loom loom) {
    final key = loom.name.toLowerCase();
    if (looms.any((l) => l.id != loom.id && l.name.toLowerCase() == key)) {
      throw ArgumentError('There is already a loom called "${loom.name}".');
    }
    return _copy(looms: _upsert(looms, loom, (l) => l.id));
  }

  Shed withWeaver(Weaver w) {
    final key = w.name.toLowerCase();
    if (weavers.any((x) => x.id != w.id && x.name.toLowerCase() == key)) {
      throw ArgumentError('There is already a weaver called "${w.name}".');
    }
    return _copy(weavers: _upsert(weavers, w, (x) => x.id));
  }

  Shed withBeam(Beam b) {
    if (loomById(b.loomId) == null) throw ArgumentError('Pick a loom.');
    final key = b.number.toLowerCase();
    if (beams.any((x) => x.id != b.id && x.number.toLowerCase() == key)) {
      throw ArgumentError('Beam number "${b.number}" is already used.');
    }
    return _copy(beams: _upsert(beams, b, (x) => x.id));
  }

  /// A loom, weaver or beam that has log entries cannot be deleted: the
  /// history would lose its names. Finish a beam instead.
  Shed withoutLoom(String id) {
    if (entries.any((e) => e.loomId == id)) {
      throw ArgumentError('This loom has log entries; it cannot be deleted.');
    }
    return _copy(
      looms: [...looms.where((l) => l.id != id)],
      beams: [...beams.where((b) => b.loomId != id)],
    );
  }

  Shed withoutWeaver(String id) {
    if (entries.any((e) => e.weaverId == id)) {
      throw ArgumentError('This weaver has log entries; they stay listed.');
    }
    return _copy(weavers: [...weavers.where((w) => w.id != id)]);
  }

  Shed withoutBeam(String id) {
    if (entries.any((e) => e.beamId == id)) {
      throw ArgumentError('This beam has log entries; mark it finished.');
    }
    return _copy(beams: [...beams.where((b) => b.id != id)]);
  }

  /// Adds or replaces a log entry after checking it against the rest of the
  /// record: the loom, weaver and beam exist, the beam is on that loom, and
  /// the same loom, day and shift is not already logged.
  Shed withEntry(Entry e) {
    if (loomById(e.loomId) == null) throw ArgumentError('Pick a loom.');
    if (e.weaverId != null && weaverById(e.weaverId) == null) {
      throw ArgumentError('That weaver is not in the list.');
    }
    final beam = beamById(e.beamId);
    if (e.beamId != null) {
      if (beam == null) throw ArgumentError('That beam is not in the list.');
      if (beam.loomId != e.loomId) {
        throw ArgumentError('Beam ${beam.number} is on a different loom.');
      }
      final existing = _find(entries, (x) => x.id == e.id);
      if (beam.finished && existing?.beamId != e.beamId) {
        throw ArgumentError('Beam ${beam.number} is already finished.');
      }
    }
    final shiftKey = e.shift.trim().toLowerCase();
    final clash = entries.any(
      (x) =>
          x.id != e.id &&
          x.loomId == e.loomId &&
          x.day == e.day &&
          x.shift.trim().toLowerCase() == shiftKey,
    );
    if (clash) {
      throw ArgumentError(
        '${loomById(e.loomId)!.name} already has a ${e.shift} log '
        'for ${shortDay(e.day)}.',
      );
    }
    return _copy(entries: _upsert(entries, e, (x) => x.id));
  }

  Shed withoutEntry(String id) =>
      _copy(entries: [...entries.where((e) => e.id != id)]);

  Map<String, Object?> toJson() => {
    'version': 1,
    'settings': settings.toJson(),
    'looms': [for (final x in looms) x.toJson()],
    'weavers': [for (final x in weavers) x.toJson()],
    'beams': [for (final x in beams) x.toJson()],
    'entries': [for (final x in entries) x.toJson()],
  };

  /// Reads a stored record. Rows that do not parse are dropped one by one
  /// rather than losing the whole record to one bad row.
  static Shed fromJson(Object? raw) {
    if (raw is! Map) return Shed.empty;
    List<T> list<T>(String key, T? Function(Object?) read) {
      final xs = raw[key];
      if (xs is! List) return const [];
      return [for (final x in xs) ?read(x)];
    }

    return Shed(
      settings: Settings.fromJson(raw['settings']),
      looms: list('looms', Loom.fromJson),
      weavers: list('weavers', Weaver.fromJson),
      beams: list('beams', Beam.fromJson),
      entries: list('entries', Entry.fromJson),
    );
  }
}
