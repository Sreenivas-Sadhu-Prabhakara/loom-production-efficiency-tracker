import 'package:flutter/foundation.dart';

import '../domain/format.dart';
import '../domain/model.dart';
import 'shed_repository.dart';

/// Holds the record the app is showing and writes every change straight to
/// the device.
///
/// All the rules live in [Shed]; this class only decides when to save, where
/// new ids come from, and what "today" is (injectable, so tests control it).
class ShedStore extends ChangeNotifier {
  ShedStore(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _shed = _repository.load();

  final ShedRepository _repository;
  final DateTime Function() _clock;

  Shed _shed;
  Shed get shed => _shed;

  String today() => isoDay(_clock());

  bool get isPersistent => _repository.isPersistent;

  /// The saved record was there but could not be read, so the shed is empty.
  bool get readFailed => _repository.readFailed;

  /// Set when the last write could not be stored, so the UI can say so
  /// instead of pretending the record is safe.
  String? _saveError;
  String? get saveError => _saveError;

  int _sequence = 0;

  /// Ids only need to be unique on one device: clock plus a counter.
  String newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  /// Applies [change] to the record. Throws the [ArgumentError] the rules
  /// raise, unchanged, so a form can show its message.
  Future<void> update(Shed Function(Shed) change) async {
    final next = change(_shed);
    if (identical(next, _shed)) return;
    _shed = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok ? null : 'This device would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  /// Wipes the device. There is no copy anywhere else, so the caller must
  /// confirm first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _shed = Shed.empty;
    notifyListeners();
  }
}
