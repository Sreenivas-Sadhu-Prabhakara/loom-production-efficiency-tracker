import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/model.dart';

/// Reads and writes the whole record to the device's own storage: one JSON
/// document under one key. A shed's looms, beams and a few years of daily
/// logs are small, so a database engine would add moving parts for no gain.
///
/// There is no server and no sync. Nothing in this class opens a socket.
class ShedRepository {
  ShedRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that would not hand over its storage. The app still runs
  /// and still adds up; it just cannot keep anything, and says so.
  ShedRepository.unavailable() : _prefs = null;

  static const String storageKey = 'loomtrack.shed.v1';

  /// Where a document that could not be read is kept, so that the next save
  /// does not destroy the only copy.
  static const String damagedKey = '$storageKey.damaged';

  final SharedPreferences? _prefs;

  /// True when [load] found a document it could not read.
  bool get readFailed => _readFailed;
  bool _readFailed = false;

  bool get isPersistent => _prefs != null;

  /// A missing document opens as an empty shed. So does one that cannot be
  /// read, but it is copied to [damagedKey] and [readFailed] is set; bad rows
  /// inside a good document are dropped one by one.
  Shed load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) return Shed.empty;
    try {
      final document = jsonDecode(raw);
      if (document is Map) return Shed.fromJson(document);
    } on FormatException {
      // Falls through to the damaged case below.
    }
    _readFailed = true;
    unawaited(_prefs?.setString(damagedKey, raw));
    return Shed.empty;
  }

  /// Returns false if the platform refused to store it.
  Future<bool> save(Shed shed) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(shed.toJson()));
  }

  Future<bool> clear() async {
    _readFailed = false;
    await _prefs?.remove(damagedKey);
    return await _prefs?.remove(storageKey) ?? true;
  }
}
