import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/spin_history_entry.dart';

/// Persists and retrieves spin history entries using [SharedPreferences].
class SpinHistoryService {
  SpinHistoryService([this._preferences]);

  static const String storageKey = 'spinova_spin_history_v1';
  static const int maxStoredEntries = 200;

  SharedPreferences? _preferences;

  Future<SharedPreferences> _prefs() async {
    return _preferences ??= await SharedPreferences.getInstance();
  }

  /// Loads stored spin history entries, ordered newest first.
  Future<List<SpinHistoryEntry>> loadHistory() async {
    try {
      final SharedPreferences prefs = await _prefs();
      final String? raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const <SpinHistoryEntry>[];

      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const <SpinHistoryEntry>[];

      final List<SpinHistoryEntry> entries = <SpinHistoryEntry>[];
      for (final Object? item in decoded) {
        final SpinHistoryEntry? parsed = SpinHistoryEntry.fromJson(item);
        if (parsed != null) {
          entries.add(parsed);
        }
      }
      return entries;
    } catch (_) {
      return const <SpinHistoryEntry>[];
    }
  }

  /// Saves [entries] to persistent local storage (capped at [maxStoredEntries]).
  Future<void> saveHistory(List<SpinHistoryEntry> entries) async {
    try {
      final SharedPreferences prefs = await _prefs();
      final List<SpinHistoryEntry> trimmed = entries.length > maxStoredEntries
          ? entries.sublist(0, maxStoredEntries)
          : entries;
      final String encoded = jsonEncode(
        trimmed.map((SpinHistoryEntry e) => e.toJson()).toList(),
      );
      await prefs.setString(storageKey, encoded);
    } catch (_) {
      // Ignore storage errors so gameplay stays uninterrupted.
    }
  }

  /// Clears all saved spin history entries.
  Future<void> clearHistory() async {
    try {
      final SharedPreferences prefs = await _prefs();
      await prefs.remove(storageKey);
    } catch (_) {}
  }
}
