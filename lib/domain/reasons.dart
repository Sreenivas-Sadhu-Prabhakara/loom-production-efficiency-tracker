/// Why a loom stood idle. A fixed list, so the Pareto groups the same cause
/// the same way every day instead of splitting it across spellings.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// Who usually has to act on a cause: it is what turns a Pareto into a
/// to-do list (sizing, the fitter, the yarn supplier, the labour contractor).
enum Owner { yarn, maintenance, power, labour, planning, other }

const Map<Owner, String> ownerLabels = {
  Owner.yarn: 'Yarn / sizing',
  Owner.maintenance: 'Fitter / maintenance',
  Owner.power: 'Power supply',
  Owner.labour: 'Weavers',
  Owner.planning: 'Orders / planning',
  Owner.other: 'Other',
};

class IdleReason {
  const IdleReason(this.code, this.label, this.owner);

  /// Stored in the record. Never renamed: old entries must keep meaning.
  final String code;
  final String label;
  final Owner owner;
}

const List<IdleReason> idleReasons = [
  IdleReason('warp_break', 'Warp breaks', Owner.yarn),
  IdleReason('weft_break', 'Weft breaks', Owner.yarn),
  IdleReason('no_weft', 'No weft yarn', Owner.yarn),
  IdleReason('beam_change', 'Beam change / gaiting', Owner.planning),
  IdleReason('no_beam', 'No beam / no order', Owner.planning),
  IdleReason('doffing', 'Cloth doffing', Owner.other),
  IdleReason('mechanical', 'Mechanical breakdown', Owner.maintenance),
  IdleReason('electrical', 'Electrical fault', Owner.maintenance),
  IdleReason('power_cut', 'Power cut', Owner.power),
  IdleReason('no_weaver', 'No weaver', Owner.labour),
  IdleReason('other', 'Other', Owner.other),
];

final Map<String, IdleReason> _byCode = {
  for (final r in idleReasons) r.code: r,
};

bool isKnownReason(String code) => _byCode.containsKey(code);

/// An unknown code (from a newer version, or a hand-edited file) still shows,
/// under its own code, rather than disappearing from the totals.
IdleReason reasonFor(String code) =>
    _byCode[code] ?? IdleReason(code, code, Owner.other);
