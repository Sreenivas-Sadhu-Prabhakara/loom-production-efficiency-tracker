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

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing or corrupt document opens as an empty shed rather than an
  /// error; bad rows inside a good document are dropped one by one.
  Shed load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) return Shed.empty;
    try {
      return Shed.fromJson(jsonDecode(raw));
    } on FormatException {
      return Shed.empty;
    }
  }

  /// Returns false if the platform refused to store it.
  Future<bool> save(Shed shed) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(shed.toJson()));
  }

  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
