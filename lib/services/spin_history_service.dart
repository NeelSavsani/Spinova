import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/spin_history_entry.dart';

/// Persists and retrieves spin history entries using [SharedPreferences].
class SpinHistoryService {
  SpinHistoryService([this._preferences]);

  static const String storageKey = 'spinova_spin_history_v1';
  static const String completedSpinsKey = 'spinova_completed_spins_v1';
  static const String rewardSpinsKey = 'spinova_reward_spins_v1';
  static const String remainingSpinsKey = 'spinova_remaining_spins_v1';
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

  /// Loads the number of completed spins for the current spin cycle.
  Future<int> loadCompletedSpins() async {
    try {
      final SharedPreferences prefs = await _prefs();
      final int? saved = prefs.getInt(completedSpinsKey);
      if (saved != null && saved >= 0) return saved;
      final List<SpinHistoryEntry> history = await loadHistory();
      return history.length;
    } catch (_) {
      return 0;
    }
  }

  /// Persists the number of completed spins for the current spin cycle.
  Future<void> saveCompletedSpins(int count) async {
    try {
      final SharedPreferences prefs = await _prefs();
      await prefs.setInt(completedSpinsKey, count < 0 ? 0 : count);
    } catch (_) {}
  }

  /// Loads persisted per-reward spin quotas, if stored.
  Future<List<int>?> loadRewardSpins() async => _loadIntList(rewardSpinsKey);

  /// Persists per-reward spin quotas.
  Future<void> saveRewardSpins(List<int> spins) async =>
      _saveIntList(rewardSpinsKey, spins);

  /// Loads remaining per-reward spins for the current cycle, if stored.
  Future<List<int>?> loadRemainingSpins() async =>
      _loadIntList(remainingSpinsKey);

  /// Persists remaining per-reward spins for the current cycle.
  Future<void> saveRemainingSpins(List<int> remaining) async =>
      _saveIntList(remainingSpinsKey, remaining);

  Future<List<int>?> _loadIntList(String key) async {
    try {
      final SharedPreferences prefs = await _prefs();
      final String? raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return null;
      return decoded
          .whereType<int>()
          .map((int v) => v < 0 ? 0 : v)
          .toList(growable: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveIntList(String key, List<int> values) async {
    try {
      final SharedPreferences prefs = await _prefs();
      await prefs.setString(key, jsonEncode(values));
    } catch (_) {}
  }
}
