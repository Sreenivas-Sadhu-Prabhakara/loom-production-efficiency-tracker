import 'package:loomtrack/domain/model.dart';

/// The worked example from the README and the explainer site.
///
/// Loom 7, rated 180 picks/min, one 12-hour day shift (720 min) on beam
/// B-101 (60 PPI). Idle: warp breaks 45 min, power cut 60 min, weft breaks
/// 15 min. The pick counter read 97,200.
Shed workedExample() {
  var shed = Shed.empty
      .withLoom(Loom(id: 'l7', name: 'Loom 7', ratedPpm: 180))
      .withWeaver(Weaver(id: 'w1', name: 'Ramesh'))
      .withBeam(
        Beam(
          id: 'b101',
          loomId: 'l7',
          number: 'B-101',
          sort: '60s cotton sheeting',
          lengthCm: 100000,
          ppi: 60,
        ),
      );
  shed = shed.withEntry(
    Entry(
      id: 'e1',
      day: '2026-12-08',
      shift: 'Day',
      loomId: 'l7',
      ratedPpm: 180,
      scheduledMin: 720,
      weaverId: 'w1',
      beamId: 'b101',
      picks: 97200,
      stops: [
        Stop('warp_break', 45),
        Stop('power_cut', 60),
        Stop('weft_break', 15),
      ],
    ),
  );
  return shed;
}

Entry entry({
  required String id,
  String day = '2026-12-08',
  String shift = 'Day',
  String loomId = 'l7',
  int ratedPpm = 180,
  int scheduledMin = 720,
  String? weaverId,
  String? beamId,
  int? picks,
  int? wovenCm,
  List<Stop> stops = const [],
}) => Entry(
  id: id,
  day: day,
  shift: shift,
  loomId: loomId,
  ratedPpm: ratedPpm,
  scheduledMin: scheduledMin,
  weaverId: weaverId,
  beamId: beamId,
  picks: picks,
  wovenCm: wovenCm,
  stops: stops,
);
